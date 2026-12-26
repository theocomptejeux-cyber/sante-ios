# Installer Santé sur ton iPhone, gratuitement et sans Mac

Le principe, en une phrase : un Mac de GitHub compile l'app pour toi
(gratuit), puis AltStore l'installe sur ton iPhone avec ton identifiant
Apple gratuit. L'app demande ensuite **elle-même** l'autorisation Apple
Santé et lit tes données directement sur l'iPhone — aucun serveur,
aucun passage par Muse, rien ne quitte ton téléphone.

Il te faut : ton iPhone, un ordinateur **Windows**, le câble USB de
l'iPhone, et ton identifiant Apple gratuit.
*(Tu es sous Linux ? AltStore n'existe pas officiellement pour Linux :
il te faudra un Windows, ou la voie TestFlight avec le compte
développeur payant.)*

---

## Étape A — Compiler l'app sur GitHub (gratuit)

1. Crée un compte gratuit sur [github.com](https://github.com) si tu
   n'en as pas.
2. Crée un nouveau dépôt : bouton **New repository**, nom par exemple
   `sante-ios`.
   - **Public ou privé ?** En dépôt **public**, les minutes de
     compilation macOS de GitHub Actions sont gratuites. En dépôt
     **privé**, elles sont limitées chaque mois selon ton plan, puis
     payantes — une compilation de cette app prend quelques minutes,
     mais vérifie ton quota si tu choisis privé. Dans le doute,
     prends **public** : le dépôt ne contient que du code, **aucune
     donnée de santé** (tes données restent sur ton iPhone, le code
     n'en contient pas une seule).
3. Téléverse le **contenu** du dossier `Sante/` dans le dépôt
   (pas le fichier zip, et pas le dossier `Sante` lui-même : son
   contenu). Sur la page du dépôt : **Add file → Upload files**, puis
   glisse tout le contenu du dossier. Vérifie qu'à la racine du dépôt
   on voit bien `Sante.xcodeproj`, `Sante/`, `SanteWidget/`,
   `README.md` et le dossier `.github/`.
   - ⚠️ Le dossier `.github` est parfois masqué dans l'explorateur
     Windows : active « Éléments masqués » dans l'onglet Affichage si
     tu ne le vois pas. Sans lui, la compilation ne démarrera pas.
4. Va dans l'onglet **Actions** du dépôt. Si GitHub demande
   d'activer les workflows, accepte. Clique sur **Build IPA** dans la
   colonne de gauche, puis **Run workflow → Run workflow**.
   (La compilation démarre aussi toute seule à chaque envoi de code
   sur la branche `main`.)
5. Attends la fin (quelques minutes). Quand le rond devient une
   coche verte, clique sur la compilation terminée, puis télécharge
   l'artefact **`Sante-unsigned-ipa`** en bas de la page.
   Décompresse le zip téléchargé : dedans se trouve
   **`Sante-unsigned.ipa`**, c'est le fichier à installer.
   - Si la compilation échoue (croix rouge) : clique dessus, ouvre
     l'étape en échec et copie les lignes rouges `error:` — ou
     télécharge l'artefact `build-log`. Renvoie-moi ces lignes, je
     corrige le code et tu relances. C'est la toute première
     compilation réelle du projet, une petite erreur est possible.

## Étape B — Installer AltStore depuis Windows

AltStore est l'outil gratuit qui signe l'app avec ton identifiant
Apple et l'installe sur ton iPhone.

1. Installe **iTunes** et **iCloud** depuis le site d'Apple
   ([apple.com](https://www.apple.com/fr/itunes/) et
   [apple.com/icloud](https://www.apple.com/fr/icloud/)) —
   **pas** les versions du Microsoft Store, AltStore ne fonctionne
   pas avec.
2. Télécharge **AltServer** pour Windows depuis
   [altstore.io](https://altstore.io), décompresse et installe-le.
3. Branche ton iPhone en **USB**, déverrouille-le et touche
   **Faire confiance** si l'iPhone le demande.
4. Ouvre iTunes, sélectionne ton iPhone et active
   **Synchroniser avec cet iPhone en Wi-Fi** (ça servira pour les
   rafraîchissements sans câble).
5. Lance AltServer (icône dans la barre des tâches, en bas à
   droite). Clique dessus → **Install AltStore** → ton iPhone.
   Saisis ton identifiant Apple et son mot de passe **dans cette
   fenêtre AltServer uniquement** — nulle part ailleurs, jamais sur
   un site ou dans un message. Si ton compte a la double
   authentification, AltServer te demandera le code reçu sur
   l'iPhone, c'est normal.
6. Sur l'iPhone : **Réglages → Confidentialité et sécurité → Mode
   développeur** → active-le (l'iPhone redémarre, confirme après).
7. Toujours sur l'iPhone : **Réglages → Général → VPN et gestion de
   l'appareil** → touche ton identifiant Apple → **Faire confiance**.

AltStore doit maintenant s'ouvrir sur ton iPhone.

## Étape C — Installer Santé

1. Dans AltStore sur l'iPhone : onglet **Mes apps** → **+** en haut
   à gauche → choisis le fichier **`Sante-unsigned.ipa`** (transfère-le
   d'abord sur l'iPhone, par exemple via Fichiers/iCloud Drive, ou
   laisse-le sur l'ordinateur et utilise l'alternative ci-dessous).
   - Alternative depuis Windows : **Maj + clic** sur l'icône
     AltServer → **Sideload .ipa** → ton iPhone → choisis
     `Sante-unsigned.ipa`.
2. Si AltStore demande s'il faut garder l'**extension widget**,
   choisis de la **garder activée** (sinon pas de widgets
   « Résumé du jour », « Dernière nuit » et « Cœur »).
3. Ouvre l'app **Santé** sur ton écran d'accueil. Au premier
   lancement, elle te demande **l'autorisation Apple Santé** :
   touche « Autoriser Apple Santé », puis active les catégories
   demandées (sommeil, fréquence cardiaque, etc.) et valide.
   Autorise aussi les **notifications** quand l'app les demande
   (pour les alertes cœur).

C'est tout : l'app lit maintenant ton sommeil et ton cœur
directement dans Apple Santé, sur ton iPhone.

---

## Les limites honnêtes de la voie gratuite

- **7 jours de signature.** Avec un identifiant Apple gratuit, l'app
  expire au bout de 7 jours. AltStore la rafraîchit automatiquement
  si ton iPhone et ton ordinateur sont sur le **même Wi-Fi** et
  qu'AltServer tourne sur l'ordinateur allumé. Pense à laisser
  l'ordinateur allumé de temps en temps, ou rafraîchis à la main
  dans AltStore (Mes apps → bouton de rafraîchissement).
- **3 apps maximum** installées par cette méthode en même temps
  (AltStore compte pour une).
- **HealthKit et le widget** sont provisionnés grâce à la signature
  spéciale du fichier `.ipa` (entitlements inclus), mais c'est à
  vérifier au premier lancement : si la demande d'autorisation
  Apple Santé **n'apparaît pas**, si l'app **plante** à l'ouverture
  des données ou si le widget reste vide, renvoie-moi le message
  d'erreur exact — je corrigerai ou on changera de voie.
- Ton **mot de passe Apple** ne se saisit que dans AltServer /
  AltStore officiels (altstore.io). Jamais sur un site, jamais dans
  un message, même à moi.

## Dépannage rapide

- **La compilation GitHub échoue** : onglet Actions → compilation en
  croix rouge → copie les lignes `error:` en rouge (ou l'artefact
  `build-log`) et renvoie-les-moi.
- **AltServer ne voit pas ton iPhone** : câble USB branché, iPhone
  déverrouillé, « Faire confiance » accepté, iTunes/iCloud bien
  installés depuis apple.com (pas le Microsoft Store), même Wi-Fi.
  Redémarre AltServer et réessaie.
- **Santé ne s'ouvre plus après quelques jours** : signature de
  7 jours expirée. Ouvre AltStore (ordinateur allumé, même Wi-Fi,
  AltServer lancé) et rafraîchis l'app dans **Mes apps**. Tes
  données ne sont pas perdues, elles sont dans Apple Santé.
- **« Limite d'App IDs atteinte »** : Apple limite le nombre
  d'identifiants d'apps gratuits par semaine. Attends quelques
  jours, ou supprime d'anciennes apps sideloadées que tu n'utilises
  plus.
- **L'app s'ouvre mais aucune donnée** : vérifie dans
  **Réglages → Santé → Accès aux données et appareils → Santé**
  que les catégories sont bien activées.
