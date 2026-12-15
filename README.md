# FAS - Suivi d'Avancement & Simulation Réelle de Guilde

Application web mobile-first responsive conçue pour le suivi d'avancement, la simulation de dépense réelle des ressources et les classements de guilde (**Compétences**, **Œufs**, **Montures**, **Forge**). Directement hébergeable sur **GitHub Pages** avec une base de données temps réel **Supabase**.

---

## 🚀 1. Mise à jour ou Installation Supabase

Votre base de données Supabase existante est prête. Aucune table ni donnée existante n'est écrasée ou supprimée.

### Option A : Si vous avez déjà la table `fm_big6_players` (Mise à jour rapide)
1. Allez sur votre console Supabase : [https://supabase.com/dashboard](https://supabase.com/dashboard)
2. Cliquez sur **SQL Editor** dans le menu de gauche.
3. Collez et exécutez la commande suivante :

```sql
-- Ajout des créneaux horaires souhaités (matin, midi, soir, rush)
ALTER TABLE public.fm_big6_players 
ADD COLUMN IF NOT EXISTS available_slots TEXT[] DEFAULT '{}';

-- Ajout des fusions disponibles tout de suite pour les Œufs (0 à 10 000)
ALTER TABLE public.fm_big6_players 
ADD COLUMN IF NOT EXISTS eggs_fusions INTEGER NOT NULL DEFAULT 0 
CHECK (eggs_fusions >= 0 AND eggs_fusions <= 10000);

-- Ajout des fusions disponibles tout de suite pour les Montures (0 à 10 000)
ALTER TABLE public.fm_big6_players 
ADD COLUMN IF NOT EXISTS mount_fusions INTEGER NOT NULL DEFAULT 0 
CHECK (mount_fusions >= 0 AND mount_fusions <= 10000);
```

### Option B : Mise à jour Audit, Niveau 150 & Plafond Fusions Monture (Recommandée)
Si votre table existe déjà, exécutez le script unifié [`sql/audit_improvements.sql`](./sql/audit_improvements.sql) dans **SQL Editor** (strictement limité aux tables `fm_big6_*`, 100 % idempotent) : il ajoute les colonnes `want_*_ascension` et `clan_vials` avec backfill depuis `available_slots`, relève le plafond `mount_fusions` à `10 000`, et ajoute un trigger serveur de validation des votes sur `fm_big6_votes`.
Pour une installation ou mise à niveau partielle, [`sql/update_level_150.sql`](./sql/update_level_150.sql) et [`sql/update_mount_fusions_10000.sql`](./sql/update_mount_fusions_10000.sql) restent disponibles séparément.

### Option C : Si vous partez de zéro (Nouvelle base)
Exécutez le script complet disponible dans [`sql/create_tables.sql`](./sql/create_tables.sql).

### Compte Administrateur (`admin@admin.fr`)
1. Dans le menu de gauche Supabase, cliquez sur **Authentication** > **Users** > **Add user** > **Create user**.
2. Renseignez `admin@admin.fr`, votre mot de passe, et cochez **Auto Confirm User?**.

---

## 🧮 2. Moteur de Simulation Réelle & Barème

Pour simuler le franchissement des niveaux d'ascension (100 niveaux par palier d'ascension), le jeu applique une réduction du coût selon le niveau de technologie débloqué (Tech 0 à 5) :

| Tech | Monture (clés pour 100 niv.) | Compétence (tickets pour 100 niv.) | Œufs (œufs pour 100 niv.) |
| :---: | :---: | :---: | :---: |
| **0** | 99 000 | 379 800 | 191 400 |
| **1** | 86 400 | 360 810 | 174 000 |
| **2** | 74 250 | 341 820 | 159 500 |
| **3** | 65 532 | 322 830 | 147 300 |
| **4** | 56 600 | 303 840 | 136 800 |
| **5** | 50 160 | 284 850 | 127 600 |

*Remarque pour les niveaux 101 à 150 (Ascension 3 uniquement) :* Le coût par palier suit le tableau progressif officiel des invocations (indexé sur Tech 5 pour Compétences/Œufs et Tech 4 pour Monture, avec application du ratio de réduction pour les autres niveaux de tech).

*Remarque pour la Forge :* L'avancement (0 à 35 par palier) ne fait pas l'objet d'un barème de dépense par tech et reste calculé directement sur les valeurs saisies.

---

## ⚔️ 3. Formules des Points de Guerre (War Points)

Dans la vue **Ordre d'Ascension**, les points de guerre sont calculés en direct pour chaque joueur sur la somme exacte des invocations franchies grâce aux ressources dépensées (`110 / 23 / 20` invocations par niveau jusqu'à `100`, puis le barème progressif du tableau pour `101` à `150`) :

1. **Compétence :**
   $$\text{Points} = \text{invocations\_franchies} \times 175$$
2. **Œufs :**
   $$\text{Points} = (\text{fusions\_œufs} \times 2250) + (\text{invocations\_franchies} \times 2250)$$
3. **Monture :**
   $$\text{Points} = (\text{fusions\_monture} \times 1080) + (\text{invocations\_franchies} \times 1080 \times 2)$$

---

## 🏆 4. Les 4 Vues de Classements

L'onglet **Résultats** propose 4 vues dynamiques :

1. **🏆 Classement Réel (Vue par défaut)** :
   - Combine les classements simulés des 4 catégories (Compétence simulée, Œufs simulés, Monture simulée, Forge).
   - Somme des rangs réels : le joueur avec le score le plus faible est classé 1er.
2. **📊 Classement Hors Ressources** :
   - Ancien classement général basé uniquement sur les valeurs actuelles brutes saisies (sans simulation de dépense).
3. **⚡ Classement d'Avancement Réel** :
   - Disponible pour les 4 catégories (Compétences, Œufs, Montures, Forge).
   - Affiche l'Ascension Finale simulée, le niveau atteint, les niveaux franchis et les ressources résiduelles.
4. **🚀 Ordre d'Ascension (Rush)** :
   - Disponible pour **Compétences**, **Œufs** et **Montures**.
   - **Seuil Rush 30/100** : Chaque nouvelle ascension entamée exige d'atteindre au minimum le niveau `30/100`. En Ascension 3 (`100–149`), la progression continue librement jusqu'au palier maximal **Ascension 3, Niveau 150**.
   - **Les Élus (en jaune doré)** : Tous les joueurs encore éligibles (y compris en **Asc. 3 Niv. 100–149** ou **Niv. 150 avec fusions**) ayant coché *« Je veux faire mon ascension »*, classés par **Points de Guerre prévisionnels** décroissants.
   - **Suite du classement** : Joueurs encore éligibles n'ayant pas coché le souhait d'ascension, suivis en toute fin de tableau par les joueurs complètement bloqués (`Asc. 3 Niv. 150` avec `0` fusion).
   - Le badge **⚡ Rush 01h-02h** indique la disponibilité au rush nocturne.

---

## 📱 5. Formulaire d'Inscription (Wizard Mobile)

- **Étape 1 (Identité)** : Saisie du pseudo (détection et pré-remplissage automatique des données existantes + alerte sur doublon d'espaces).
- **Étape 2 (Disponibilité & Ascension)** : Disponibilité au rush nocturne (`01h00 - 02h00`), souhaits d'ascension (Compétences, Œufs, Monture) et **Fioles de clan** (`0` à `10 000`, informatif).
- **Étape 3 (Compétences)** : Tickets (0 à 2M), Ascension (0 à 3), Niveau (0 à 100, ou 0 à 150 en Asc. 3), Tech (0 à 5).
- **Étape 4 (Œufs)** : Œufs (0 à 1.5M), Ascension (0 à 3), Niveau (0 à 100, ou 0 à 150 en Asc. 3), Tech (0 à 5) + **Fusions disponibles tout de suite** (0 à 10k).
- **Étape 5 (Montures)** : Clés (0 à 1M), Ascension (0 à 3), Niveau (0 à 100, ou 0 à 150 en Asc. 3), Tech (0 à 5) + **Fusions disponibles tout de suite** (0 à 10k).
- **Étape 6 (Forge)** : Marteaux (0 à 500k), Ascension (0 à 3), Niveau (0 à 35).

---

## 🔒 6. Portail Administrateur Sécurisé

- Bouton secret en forme de cadenas tout en bas à droite de l'écran.
- Connexion via Supabase Auth (`admin@admin.fr`).
- Permet la suppression définitive de joueurs (démission, fausse manipulation) avec confirmation.
- La session est isolée en `sessionStorage` pour qu'aucun utilisateur lambda ne soit connecté en administrateur par défaut.

---

## 🌐 7. Déploiement sur GitHub Pages

1. Créez un dépôt GitHub et poussez tous les fichiers à la racine.
2. Allez dans **Settings** > **Pages** de votre dépôt.
3. Dans **Build and deployment**, sélectionnez **Deploy from a branch**, branche `main`, dossier `/(root)`.
4. Cliquez sur **Save**. L'application est en ligne !

---

## 📂 8. Arborescence du Projet

```
FAS/
├── index.html                 # Application SPA complète responsive
├── style.css                  # Thème dark gaming, cartes des 4 Élus, badges
├── app.js                     # Logique applicative, formulaires et affichage
├── supabaseClient.js          # Client Supabase v2 (Auth, CRUD, RLS)
├── rankingEngine.js           # Moteur de simulation réelle, points de guerre et 4 élus
├── sql/
│   └── create_tables.sql      # Script SQL complet et non destructif pour Supabase
├── README.md                  # Documentation complète
├── Forge FM.png               # Icône Marteaux de forge
├── Monture FM.png             # Icône Clés de monture
├── Tickets FM.png             # Icône Tickets de compétences
└── oeufs FM.png               # Icône Œufs de compagnon
```
