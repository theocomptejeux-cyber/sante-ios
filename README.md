# Santé — app iOS native (sommeil + cœur)

> **Tu n'as pas de Mac ?** Suis **[GUIDE-GRATUIT.md](GUIDE-GRATUIT.md)** :
> compilation gratuite sur GitHub Actions + installation via AltStore
> depuis un ordinateur Windows, sans Mac et sans compte payant.
> Le reste de ce README décrit la voie classique avec Xcode sur Mac.

App iPhone native en SwiftUI qui demande **elle-même** l'autorisation Apple Santé
(HealthKit) au premier lancement et lit tes données **directement sur ton iPhone**.
Aucun passage par Muse, aucun compte, aucun serveur : rien ne quitte l'appareil.

- Catégories **Résumé / Cœur / Sommeil**, style sombre inspiré de Bevel, anneaux de scores.
- Sélecteur de jour façon Bevel : la date en titre en haut du Résumé, touche-la pour changer de jour. L'app s'ouvre sur aujourd'hui.
- Scores fiables : sommeil /100, récupération, réserve d'énergie %, stress estimé — calculés depuis tes vraies données, comparés aux médianes de tes nuits et jours **précédents** uniquement, minimum 3 nuits de référence sinon le score n'est pas affiché (avec l'explication). « Pourquoi ces scores » montre les facteurs.
- Conseils personnalisés prouvés par tes chiffres + plan du soir avec coucher visé ajustable.
- Alertes cœur jour et nuit, seuils réglables dans Paramètres (défauts : FC au repos ≥ 100 bpm, minimum ≤ 40 bpm, moyenne de nuit ≥ 80 bpm), notifications locales, une seule alerte par mesure.
- Trois widgets simples pour l'écran d'accueil : « Résumé du jour », « Dernière nuit » et « Cœur » (petit, moyen et grand format), couleurs assorties à l'app.
- Cartes allégées, détail en pop-up au toucher ; tendances 30 jours (sommeil, récupération, stress, FC au repos) dans le Résumé.
- Score de nuit jugé sur l'entièreté de la nuit (durée, phases, continuité, cœur de nuit, signaux du corps, régularité), chaque score avec sa fiabilité et une fourchette prudente.
- Pas d'activité : uniquement sommeil et cœur.

## Ce qu'il te faut

- Un **Mac** avec **Xcode** (gratuit sur le Mac App Store, version 15 ou plus récente).
- Ton iPhone (iOS 17 ou plus récent) et son câble, ou le Wi-Fi pour l'installation sans fil.
- Un identifiant Apple (gratuit) ou un compte Apple Developer payant.

## Installation pas à pas

1. Décompresse `Sante-iOS.zip`, puis double-clique sur **`Sante.xcodeproj`** : le projet s'ouvre dans Xcode.
2. Dans la colonne de gauche, clique sur le projet **Sante** (tout en haut), puis sur la cible **Sante** → onglet **Signing & Capabilities**.
   - Coche **Automatically manage signing** (déjà coché).
   - Dans **Team**, choisis ton identifiant Apple. Si tu n'en as pas encore : Xcode › Settings › Accounts › **+** › Apple ID.
   - Fais la même chose pour la cible **SanteWidget** (même Team).
3. Si Xcode signale un conflit sur le **Bundle Identifier** (`com.theo.sante`), change-le pour quelque chose d'unique, par exemple `com.tonnom.sante`, et `com.tonnom.sante.widget` pour le widget (celui du widget doit commencer par celui de l'app).
   - Dans ce cas, change aussi l'App Group `group.com.theo.sante` en `group.com.tonnom.sante` à trois endroits : les fichiers `Sante/Sante.entitlements` et `SanteWidget/SanteWidget.entitlements`, et dans le code (`HealthKitManager.swift` et `SanteWidget.swift`, cherche `group.com.theo.sante`). Sans ça, l'app marche mais le widget reste vide.
4. Vérifie dans **Signing & Capabilities** que **HealthKit** et **App Groups** sont bien présents sur la cible Sante, et **App Groups** sur SanteWidget. Si Xcode te demande d'activer une capability, clique sur **+ Capability** et ajoute-la.
5. Branche ton iPhone au Mac. La première fois, l'iPhone demande de **faire confiance** à l'ordinateur, et peut demander d'activer le **mode développeur** : Réglages › Confidentialité et sécurité › Mode développeur › activer, puis redémarrer l'iPhone.
6. En haut de Xcode, choisis ton iPhone comme destination (à côté du bouton ▶), puis clique sur **▶ (Run)**.
7. L'app **Santé** s'installe et se lance sur ton iPhone. Au premier lancement, touche **« Autoriser Apple Santé »** : c'est l'app elle-même qui te demande l'accès au sommeil et au cœur. Autorise tout ce que tu veux lui montrer, puis autorise aussi les notifications (pour les alertes cœur).
8. Pour le widget : appui long sur l'écran d'accueil › **+** › cherche **Santé** › **Dernière nuit** › Ajouter.

## Compte gratuit ou payant ?

- **Identifiant Apple gratuit** : l'app fonctionne, mais la signature expire au bout de **7 jours** : il faut la relancer depuis Xcode (étape 6) pour la réinstaller. Tes réglages et tes données restent. Maximum 3 apps de ce type en même temps.
- **Compte Apple Developer payant** (99 $/an) : signature valable **1 an**, et possibilité d'utiliser TestFlight. Pas obligatoire pour ton usage personnel.
- Si Xcode refuse de signer en disant que ton équipe personnelle ne supporte pas la capability HealthKit, il faudra le compte payant : c'est une limite d'Apple, pas de l'app.

## Bon à savoir, en toute honnêteté

- **Alertes** : la détection se fait à la réception des données (ouverture de l'app, ou quand Apple Santé reçoit de nouvelles données et réveille l'app en arrière-plan). Ce n'est **pas du temps réel** seconde par seconde, et ce n'est **pas un diagnostic médical**. Pour le temps réel, c'est l'Apple Watch elle-même (notifications de fréquence cardiaque dans l'app Watch).
- **Scores** : ils n'apparaissent qu'après au moins 3 nuits précédentes enregistrées, le temps d'avoir une référence fiable. Le stress est **estimé** (variabilité, FC au repos, durée de sommeil), pas mesuré directement.
- **Autorisation** : révocable à tout moment dans Réglages › Santé › Accès aux données et appareils › Santé. Si tu refuses une donnée, l'app affiche honnêtement « non mesuré » plutôt qu'un chiffre inventé.
- **Données** : lecture seule, tout reste sur l'iPhone. Désinstaller l'app ne supprime pas tes données Apple Santé.

## Structure du projet

```
Sante/
├── Sante.xcodeproj        ← ouvrir celui-ci dans Xcode
├── Sante/                 ← l'app
│   ├── SanteApp.swift, ContentView.swift, Theme.swift, Models.swift
│   ├── HealthKitManager.swift   lecture HealthKit directe
│   ├── ScoreEngine.swift        calcul des scores (même partout)
│   ├── AdviceEngine.swift       conseils + plan du soir
│   ├── AlertManager.swift       alertes cœur + notifications locales
│   ├── SettingsStore.swift      seuils et réglages (sur l'iPhone)
│   ├── Views/                   Résumé, Cœur, Sommeil, Paramètres, accueil
│   ├── Assets.xcassets          icône anneaux
│   ├── Info.plist, Sante.entitlements (HealthKit + App Group)
└── SanteWidget/           ← widget « Dernière nuit »
```

Bundle ID par défaut : `com.theo.sante` (widget : `com.theo.sante.widget`), modifiable dans Xcode comme expliqué à l'étape 3.
