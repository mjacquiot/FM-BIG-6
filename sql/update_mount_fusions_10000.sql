-- ==============================================================================
-- APPLICATION FAS - MIGRATION PLAFOND FUSIONS MONTURE À 10 000
-- À exécuter dans Supabase > SQL Editor (idempotent, sans perte de données)
-- ==============================================================================

DO $$
DECLARE
    r RECORD;
BEGIN
    -- Supprimer les anciennes contraintes CHECK sur la colonne mount_fusions
    FOR r IN
        SELECT DISTINCT c.conname
        FROM pg_constraint c
        JOIN pg_class t ON t.oid = c.conrelid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = ANY(c.conkey)
        WHERE n.nspname = 'public'
          AND t.relname = 'fm_big6_players'
          AND c.contype = 'c'
          AND a.attname = 'mount_fusions'
    LOOP
        EXECUTE format('ALTER TABLE public.fm_big6_players DROP CONSTRAINT IF EXISTS %I', r.conname);
    END LOOP;
END $$;

-- Nouveau plafond pour les fusions de monture (0 à 10 000)
ALTER TABLE public.fm_big6_players
    ADD CONSTRAINT fm_big6_players_mount_fusions_check
    CHECK (mount_fusions >= 0 AND mount_fusions <= 10000);
