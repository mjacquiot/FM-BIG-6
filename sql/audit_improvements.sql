-- ==============================================================================
-- APPLICATION FAS - SCRIPT D'AMÉLIORATIONS & SÉCURISATION CIBLÉE (AUDIT)
-- IMPORTANT : Ce script ne modifie EXCLUSIVEMENT que les tables fm_big6_* :
--   - public.fm_big6_players
--   - public.fm_big6_settings
--   - public.fm_big6_polls
--   - public.fm_big6_votes
-- Aucune autre table de votre base de données n'est touchée ni supprimée.
-- Script 100% idempotent, sans perte de données.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. TABLE public.fm_big6_players : Colonnes dédiées, Plafonds & Backfill
-- ------------------------------------------------------------------------------
ALTER TABLE public.fm_big6_players
    ADD COLUMN IF NOT EXISTS want_skills_ascension BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.fm_big6_players
    ADD COLUMN IF NOT EXISTS want_eggs_ascension BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.fm_big6_players
    ADD COLUMN IF NOT EXISTS want_mount_ascension BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.fm_big6_players
    ADD COLUMN IF NOT EXISTS clan_vials INTEGER NOT NULL DEFAULT 0;

-- Suppression dynamique d'anciennes contraintes CHECK sur mount_fusions et clan_vials
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT DISTINCT c.conname
        FROM pg_constraint c
        JOIN pg_class t ON t.oid = c.conrelid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = ANY(c.conkey)
        WHERE n.nspname = 'public'
          AND t.relname = 'fm_big6_players'
          AND c.contype = 'c'
          AND a.attname IN ('mount_fusions', 'clan_vials')
    LOOP
        EXECUTE format('ALTER TABLE public.fm_big6_players DROP CONSTRAINT IF EXISTS %I', r.conname);
    END LOOP;
END $$;

ALTER TABLE public.fm_big6_players
    ADD CONSTRAINT fm_big6_players_mount_fusions_check
    CHECK (mount_fusions >= 0 AND mount_fusions <= 10000);

ALTER TABLE public.fm_big6_players
    ADD CONSTRAINT fm_big6_players_clan_vials_check
    CHECK (clan_vials >= 0 AND clan_vials <= 10000);

-- Backfill sécurisé depuis available_slots pour préserver toutes les données existantes
UPDATE public.fm_big6_players
SET
    want_skills_ascension = want_skills_ascension OR COALESCE('asc_skills' = ANY(available_slots) OR 'skills' = ANY(available_slots), false),
    want_eggs_ascension = want_eggs_ascension OR COALESCE('asc_eggs' = ANY(available_slots) OR 'eggs' = ANY(available_slots), false),
    want_mount_ascension = want_mount_ascension OR COALESCE('asc_mount' = ANY(available_slots) OR 'mount' = ANY(available_slots), false);

UPDATE public.fm_big6_players p
SET clan_vials = LEAST(10000, GREATEST(0, COALESCE((
    SELECT (regexp_match(slot, '^fioles:(\d+)$'))[1]::INTEGER
    FROM unnest(p.available_slots) AS slot
    WHERE slot ~ '^fioles:\d+$'
    LIMIT 1
), 0)))
WHERE p.clan_vials = 0
  AND EXISTS (
    SELECT 1 FROM unnest(p.available_slots) AS slot WHERE slot ~ '^fioles:\d+$'
  );

-- Politique DELETE admin (supporte app_metadata.role = 'admin' ou email admin@admin.fr)
DROP POLICY IF EXISTS "fm_big6_delete_admin" ON public.fm_big6_players;
CREATE POLICY "fm_big6_delete_admin"
    ON public.fm_big6_players
    FOR DELETE
    TO authenticated
    USING (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    );

-- ------------------------------------------------------------------------------
-- 2. TABLE public.fm_big6_votes : Contraintes & Validation Serveur (Trigger)
-- ------------------------------------------------------------------------------
-- Nettoyage défensif des lignes existantes avant ajout de contrainte
UPDATE public.fm_big6_votes
SET vote_role = 'R5'
WHERE vote_role IS NULL OR vote_role NOT IN ('Dirigeant', 'R5');

UPDATE public.fm_big6_votes
SET
    voter_pseudo = TRIM(voter_pseudo),
    voter_pseudo_normalized = LOWER(TRIM(voter_pseudo)),
    candidate_pseudo = TRIM(candidate_pseudo)
WHERE voter_pseudo <> TRIM(voter_pseudo)
   OR voter_pseudo_normalized <> LOWER(TRIM(voter_pseudo))
   OR candidate_pseudo <> TRIM(candidate_pseudo);

ALTER TABLE public.fm_big6_votes DROP CONSTRAINT IF EXISTS fm_big6_votes_role_check;
ALTER TABLE public.fm_big6_votes
    ADD CONSTRAINT fm_big6_votes_role_check
    CHECK (vote_role IN ('Dirigeant', 'R5'));

CREATE OR REPLACE FUNCTION public.validate_fm_big6_vote()
RETURNS TRIGGER AS $$
DECLARE
    poll_rec RECORD;
    existing_count INTEGER;
BEGIN
    NEW.voter_pseudo := TRIM(COALESCE(NEW.voter_pseudo, ''));
    NEW.voter_pseudo_normalized := LOWER(NEW.voter_pseudo);
    NEW.candidate_pseudo := TRIM(COALESCE(NEW.candidate_pseudo, ''));

    IF NEW.voter_pseudo = '' OR NEW.candidate_pseudo = '' THEN
        RAISE EXCEPTION 'Les pseudos votant et candidat sont obligatoires';
    END IF;

    SELECT id, is_active, allow_self_vote, max_votes
    INTO poll_rec
    FROM public.fm_big6_polls
    WHERE id = NEW.poll_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sondage introuvable';
    END IF;

    IF NOT poll_rec.is_active THEN
        RAISE EXCEPTION 'Ce sondage est clôturé';
    END IF;

    IF NOT poll_rec.allow_self_vote AND NEW.voter_pseudo_normalized = LOWER(NEW.candidate_pseudo) THEN
        RAISE EXCEPTION 'Le vote pour soi-même n''est pas autorisé dans ce sondage';
    END IF;

    IF TG_OP = 'INSERT'
       OR NEW.voter_pseudo_normalized <> OLD.voter_pseudo_normalized
       OR NEW.poll_id <> OLD.poll_id THEN
        SELECT COUNT(*)
        INTO existing_count
        FROM public.fm_big6_votes
        WHERE poll_id = NEW.poll_id
          AND voter_pseudo_normalized = NEW.voter_pseudo_normalized
          AND candidate_pseudo <> NEW.candidate_pseudo
          AND (NEW.id IS NULL OR id <> NEW.id);

        IF existing_count >= COALESCE(poll_rec.max_votes, 5) THEN
            RAISE EXCEPTION 'Quota maximum de % votes atteint pour ce sondage', COALESCE(poll_rec.max_votes, 5);
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS tr_fm_big6_votes_validate ON public.fm_big6_votes;
CREATE TRIGGER tr_fm_big6_votes_validate
    BEFORE INSERT OR UPDATE ON public.fm_big6_votes
    FOR EACH ROW
    EXECUTE FUNCTION public.validate_fm_big6_vote();

-- ------------------------------------------------------------------------------
-- 3. TABLES public.fm_big6_settings & public.fm_big6_polls : Policies Admin
-- ------------------------------------------------------------------------------
DROP POLICY IF EXISTS "fm_big6_settings_admin" ON public.fm_big6_settings;
CREATE POLICY "fm_big6_settings_admin" ON public.fm_big6_settings FOR ALL TO authenticated
    USING (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    )
    WITH CHECK (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    );

DROP POLICY IF EXISTS "fm_big6_polls_admin_insert" ON public.fm_big6_polls;
CREATE POLICY "fm_big6_polls_admin_insert" ON public.fm_big6_polls FOR INSERT TO authenticated
    WITH CHECK (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    );

DROP POLICY IF EXISTS "fm_big6_polls_admin_update" ON public.fm_big6_polls;
CREATE POLICY "fm_big6_polls_admin_update" ON public.fm_big6_polls FOR UPDATE TO authenticated
    USING (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    )
    WITH CHECK (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    );

DROP POLICY IF EXISTS "fm_big6_polls_admin_delete" ON public.fm_big6_polls;
CREATE POLICY "fm_big6_polls_admin_delete" ON public.fm_big6_polls FOR DELETE TO authenticated
    USING (
        (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
        OR (auth.jwt() ->> 'email') = 'admin@admin.fr'
    );
