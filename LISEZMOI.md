# Netflix Desktop : Netflix dans sa propre app sur Mac

Netflix Desktop ouvre Netflix dans une fenêtre à part, avec sa propre icône dans le Dock.
Vous vous connectez avec votre compte Netflix habituel, une seule fois : la connexion est gardée.

## Installer (environ 5 minutes)

1. Téléchargez le dossier **NetflixDesktop** (ou le fichier `NetflixDesktop.zip`) et placez-le dans **Téléchargements**. Double-cliquez sur le zip si besoin pour l'ouvrir.
2. Ouvrez l'app **Terminal** (Cmd + Espace, tapez « Terminal », Entrée).
3. Copiez-collez cette ligne, puis appuyez sur Entrée :

   ```
   bash ~/Downloads/NetflixDesktop/build.sh
   ```

4. **Si une fenêtre propose d'installer les « outils de ligne de commande »** : cliquez sur *Installer*, attendez la fin (quelques minutes), puis recollez la même ligne dans le Terminal.
5. Netflix Desktop s'ouvre tout seul et se trouve désormais dans **Applications**. Pour l'avoir dans le Dock : clic droit sur son icône dans le Dock → *Options* → *Garder dans le Dock*.

## Raccourcis

| Raccourci | Action |
|---|---|
| Cmd + Ctrl + F | Plein écran (la barre du haut disparaît ; souris tout en haut pour les boutons et le menu) |
| Cmd + Maj + F | Mode flottant : petite fenêtre toujours au-dessus des autres apps, sur tous les Bureaux (même raccourci pour revenir) |
| Cmd + Maj + H | Retour à l'accueil Netflix |
| Cmd + [ / Cmd + ] | Page précédente / suivante |
| Cmd + R | Recharger |
| Cmd + Q | Quitter |

## Si une vidéo refuse de se lancer

Netflix protège ses vidéos (DRM). Netflix Desktop utilise le moteur de Safari, qui gère cette protection, mais Netflix peut
parfois bloquer les apps qui ne sont pas Safari lui-même (message d'erreur avec un code du type « M7…» ou « S7…»).
Dans ce cas, la solution sans code et 100 % fiable :

1. Ouvrez **Safari** et allez sur netflix.com.
2. Menu **Fichier → Ajouter au Dock…** (macOS Sonoma 14 ou plus récent).
3. Vous obtenez une vraie app Netflix dans le Dock, avec sa propre fenêtre.

## Contenu du dossier

- `Sources/main.swift` : le code de l'app (fenêtre, menus, connexion gardée).
- `Info.plist` : la carte d'identité de l'app.
- `icon.png` : l'icône.
- `build.sh` : construit l'app et l'installe dans Applications.

Netflix Desktop est une app perso, pas une app officielle de Netflix. Il faut un abonnement Netflix actif.

## Fabriquer un .dmg (pour partager l'app)

```
bash ~/Downloads/NetflixDesktop/make-dmg.sh
```

Le fichier apparaît dans le dossier **Marc APP** de ton Bureau. La personne qui l'ouvre glisse l'app sur le raccourci « Applications ».
Comme l'app n'est pas signée par un compte développeur Apple, la première ouverture se fait par
clic droit sur l'app → *Ouvrir* → *Ouvrir*.

## Mises à jour automatiques

Menu **Netflix Desktop → Rechercher des mises à jour…** (l'app vérifie aussi toute seule au lancement).
Chaque copie de l'app porte l'empreinte (SHA) du commit dont elle vient. L'app compare cette empreinte à celle de la dernière version publiée sur GitHub : si la publiée est plus récente, elle propose la mise à jour.
Pour publier une nouvelle version : augmenter `CFBundleShortVersionString` dans `Info.plist` (ex. 1.1) et envoyer sur `main`.
GitHub construit alors le .dmg sur un Mac et crée la version `v1.1` (`.github/workflows/release.yml`).
L'app propose « Mettre à jour », puis se remplace et se relance toute seule.
