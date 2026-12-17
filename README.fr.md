# Cadre Photo

*[English version](README.md)*

Un iPad en cadre photo. Chaque jour, Cadre Photo tire des photos au hasard dans un dossier, les garde sur l'iPad et les affiche toute la journée, même sans réseau.

Il a été fait pour un vieil iPad de 64 Go qui ne peut pas accueillir une photothèque iCloud de 100 000 photos : l'iPad n'a jamais besoin d'iCloud Photos.

**Site :** [odeckmyn.github.io/cadre-photo](https://odeckmyn.github.io/cadre-photo/)

## Fonctions

- **Cadrage intelligent** : une photo remplit l'écran quand elle s'y prête, centrée sur les visages. Sinon elle est entière, sur un fond flou d'elle-même.
- **Paires** : deux photos en hauteur côte à côte sur un iPad à l'horizontale, deux photos en largeur l'une au-dessus de l'autre sur un iPad à la verticale.
- **Légendes** : lieu et date, discrètement.
- **Transitions** : fondu, fondu zoomé ou glissement, et zoom lent en option.
- **Mode nuit** : écran noir entre deux heures, les photos reviennent seules le matin ; ou bien l'iPad se verrouille pour la nuit.
- **Aucun compte, aucune publicité, aucune donnée collectée.**
- **En français et en anglais**, selon la langue de l'iPad.

## Deux façons de l'alimenter

1. **Un simple dossier** de photos (JPEG, HEIC, PNG), sur l'iPad ou dans iCloud Drive. Chaque jour, l'app en tire 50 au hasard, les réduit à la taille de l'écran et trouve elle-même les visages.
2. **Un Mac qui prépare un lot chaque nuit** (`mac-sync/`). Il tire 50 photos d'une personne dans votre photothèque, en évitant les photos déjà montrées récemment, et les dépose dans un dossier iCloud Drive. Il y ajoute le lieu et la position des visages que Photos connaît déjà. L'app affiche toujours le dernier lot.

## App iPad

Il faut Xcode et [XcodeGen](https://github.com/yonaskolb/XcodeGen) :

```bash
cd ipad-app && xcodegen generate && open CadrePhoto.xcodeproj
```

Pour compiler l'app vous-même, mettez votre propre équipe (`DEVELOPMENT_TEAM`) et votre identifiant d'app dans `ipad-app/project.yml`. Branchez l'iPad, puis ▶︎. Au premier lancement, choisissez le dossier de photos dans les réglages.

Pour un cadre dédié : iPad branché, Accès guidé activé (Réglages › Accessibilité), l'app au premier plan.

La nuit, de 23 h à 7 h par défaut (réglable dans l'app), deux modes au choix :

- **Écran noir** (par défaut) : luminosité au minimum, et les photos reviennent seules le matin. Toucher l'écran les remontre pendant 15 minutes.
- **Verrouiller l'iPad** : l'app laisse l'iPad se verrouiller selon son réglage Verrouillage automatique, ce qui permet à iOS de faire sa maintenance et sa sauvegarde iCloud. Une app ne peut pas rallumer l'écran : le matin, il faut réveiller l'iPad à la main.

## Compagnon Mac (facultatif)

Sur le Mac qui héberge la photothèque, `mac-sync/` tourne chaque nuit :

- `sync_album.py` lit la base de Photos, en lecture seule, pour trouver les photos d'une personne reconnue. Il ajoute ensuite les nouvelles à un album normal, car Apple ne laisse pas les scripts lire les albums Personnes. On peut aussi ajouter des photos à cet album à la main.
- `export_daily.py` tire 50 photos de cet album et les exporte depuis Photos. Il les réduit à 2160 px et les dépose, avec un `manifest.json`, dans `iCloud Drive/CadrePhoto/<date>/`. Le manifest donne la date, le lieu, la taille et le centre des visages de chaque photo.

```bash
cp mac-sync/config.example.sh mac-sync/config.sh   # puis y mettre la personne et l'album
python3 mac-sync/sync_album.py --person "Léa" --album "Cadre Léa" --dry-run
python3 mac-sync/export_daily.py --album "Cadre Léa" --person "Léa" --count 5
mac-sync/install_launchd.sh 23 30                  # chaque nuit à 23 h 30
tail ~/Library/Logs/CadrePhoto/sync.log
mac-sync/install_launchd.sh --uninstall
```

- Le lancement de nuit passe par une petite app AppleScript, `~/Applications/CadrePhotoSync.app`, car macOS interdit à `python3` lancé par launchd de lire la photothèque. Elle seule reçoit l'accès complet à la photothèque et le contrôle de Photos.
- Le Mac doit être allumé avec la session ouverte (écran verrouillé possible).
- Les photos sont ajoutées à l'album par paquets de 50 : au-delà, Photos demande une confirmation à l'écran, ce qui bloquerait le lancement de nuit.
- Le script ne fait qu'ajouter : il ne retire jamais une photo de l'album.

Sur l'iPad, choisissez le dossier **iCloud Drive › CadrePhoto**.

## App Store

`appstore/` contient la fiche App Store (en français et en anglais), les captures et la marche à suivre pour la soumission. Le site, avec la politique de confidentialité, est dans `docs/`, servi par GitHub Pages.

## Confidentialité

L'app ne collecte rien. Les photos sont lues dans le dossier choisi et copiées dans l'espace de l'app sur l'iPad, sans aller nulle part ailleurs. La détection des visages se fait sur l'iPad. Voir la [politique de confidentialité](https://odeckmyn.github.io/cadre-photo/privacy.html).

## Licence

[MIT](LICENSE)
