# Publier Cadre Photo sur l'App Store

Une app installée depuis l'App Store n'expire jamais, contrairement à une installation par Xcode (un an). Cadre Photo est publiée en public et gratuitement.

Ce dossier contient la fiche à remplir (en français et en anglais) et `screenshots/` : 5 captures iPad 13 pouces (2752 × 2064 et 2064 × 2752) par langue, dans `fr/` et `en/`, prêtes à déposer. L'app elle-même est en français et en anglais, selon la langue de l'iPad. L'icône est dans l'app (`ipad-app/CadrePhoto/Assets.xcassets`).

Le site, dans `docs/` et servi par GitHub Pages, fournit les trois adresses demandées par Apple :

| Champ | Adresse |
|---|---|
| URL marketing | https://odeckmyn.github.io/cadre-photo/ |
| URL d'assistance | https://odeckmyn.github.io/cadre-photo/support.html |
| URL de confidentialité | https://odeckmyn.github.io/cadre-photo/privacy.html |

## Étapes

### 1. Créer la fiche dans App Store Connect
[appstoreconnect.apple.com](https://appstoreconnect.apple.com) › Apps › **+** › Nouvelle app :

| Champ | Valeur |
|---|---|
| Plateforme | iOS |
| Nom | `Cadre Photo du jour` (« Cadre Photo » seul est sûrement pris ; l'icône sur l'iPad reste « Cadre Photo ») |
| Langue principale | Français |
| Identifiant de lot | `com.odeckmyn.CadrePhoto` |
| SKU | `cadrephoto` |
| Accès utilisateur | Accès complet |

### 2. Envoyer le build depuis Xcode (Mac devbox)
1. En haut de Xcode, choisis la destination **Any iOS Device (arm64)**.
2. **Product › Archive**.
3. Dans la fenêtre Organizer qui s'ouvre : **Distribute App › App Store Connect › Distribute**.
4. Attends le courriel d'Apple, ou 10 à 30 minutes, que le build apparaisse dans App Store Connect.

Pour chaque nouvel envoi, il faudra augmenter le numéro de build (`CURRENT_PROJECT_VERSION` dans `ipad-app/project.yml`).

### 3. Remplir la page de la version 1.0, en français
- **Captures iPad 13 pouces** : les 5 fichiers de `screenshots/fr/`, dans l'ordre. Les captures iPhone ne sont pas demandées : l'app est réservée à l'iPad.
- **Sous-titre** : `Vos photos en diaporama`
- **Description** et **mots-clés** : voir « Français » plus bas.
- **URL d'assistance**, **URL marketing** : voir le tableau plus haut.
- **Copyright** : `2026 Olivier Deckmyn`
- **Build** : choisir celui de l'étape 2.
- **Connexion requise** : non.
- **Notes pour la revue** : voir plus bas, en anglais.
- **Publication de la version** : automatique, ou manuelle si tu veux choisir le jour.

### 4. Ajouter l'anglais
En haut à droite de la page de la version, menu des langues › **Anglais (États-Unis)**. Remplis-le avec la partie « English » plus bas, et dépose les captures de `screenshots/en/`.

### 5. Le reste d'App Store Connect
- **Informations sur l'app** :
  - catégorie **Photo et vidéo**, secondaire **Style de vie** ;
  - URL de confidentialité : voir le tableau ;
  - classification par âge : répondre « Aucun » ou « Non » partout (4+).
- **Confidentialité de l'app** : « Aucune donnée collectée ».
- **Prix et disponibilité** : gratuit, tous les pays.
- **Chiffrement** : déjà déclaré dans l'app (`ITSAppUsesNonExemptEncryption = NO`), rien à répondre.

Puis **Ajouter pour vérification › Soumettre**. La revue prend en général un à trois jours.

### 6. Après la validation
- Installe l'app depuis l'App Store sur l'iPad du cadre, puis supprime la version installée par Xcode.
- Sur le site, remplace « Bientôt sur l'App Store » par le lien de l'app.
- Les mises à jour suivent le même chemin : nouveau build, nouvelle version, revue.

---

## Français

**Nom** : Cadre Photo du jour
**Sous-titre** : Vos photos en diaporama
**Mots-clés** : `cadre,photo,diaporama,famille,album,iCloud,souvenirs,écran,veille,nuit`

**Description** :

Transformez un iPad en cadre photo.

Choisissez un dossier de photos, dans iCloud Drive ou sur l'iPad : chaque jour, Cadre Photo en tire 50 au hasard, les garde sur l'iPad et les fait défiler toute la journée, même sans réseau. Inutile d'activer iCloud Photos, qui remplit vite un vieil iPad.

• Cadrage intelligent : la photo remplit l'écran quand elle s'y prête, centrée sur les visages.
• Deux photos en hauteur s'affichent côte à côte sur un iPad à l'horizontale, et deux photos en largeur l'une au-dessus de l'autre sur un iPad à la verticale.
• Lieu et date de chaque photo, en légende discrète.
• Fondu, fondu zoomé ou glissement, et zoom lent façon documentaire.
• Mode nuit : écran noir aux heures que vous choisissez, puis les photos reviennent toutes seules le matin. Ou bien l'iPad se verrouille pour la nuit.
• Aucun compte, aucune publicité, aucune donnée collectée.

Pour aller plus loin, un script libre pour Mac prépare chaque nuit un lot de photos d'une personne de votre photothèque, avec le lieu et la position des visages. Mode d'emploi sur le site.

Cadre Photo est un logiciel libre : son code est sur GitHub.

## English

**Name**: Cadre Photo – Photo Frame
**Subtitle**: Your photos, as a slideshow
**Keywords**: `photo,frame,slideshow,family,album,iCloud,memories,display,night,offline`

**Description**:

Turn an iPad into a photo frame.

Pick a folder of photos, in iCloud Drive or on the iPad. Every day, Cadre Photo draws 50 of them at random, keeps them on the iPad and shows them all day long, even offline. There is no need to turn on iCloud Photos, which quickly fills up an old iPad.

• Smart framing: a photo fills the screen when it suits it, centred on the faces.
• Two portrait photos side by side on a landscape iPad, and two landscape photos stacked on a portrait one.
• Place and date of each photo, as a discreet caption.
• Fade, zooming fade or slide, plus an optional slow zoom.
• Night mode: a black screen during the hours you choose, with the photos back by themselves in the morning. Or the iPad locks for the night.
• No account, no ads, no data collected.

Going further: a free Mac script prepares a set of photos of one person from your Photos library every night, with the place and the faces' position. See the website.

Available in English and French. Cadre Photo is open source: its code is on GitHub.

## Notes pour la revue (anglais)

> Cadre Photo is a photo frame app for iPad. It needs no account.
>
> To test it:
> 1. Put a few photos (JPEG, HEIC or PNG) in any folder in the Files app, on the iPad or in iCloud Drive.
> 2. Launch the app. The settings sheet opens: tap "Choose Folder…" and pick that folder.
> 3. Tap "OK". The app copies up to 50 photos and starts the slideshow.
>
> Tap the screen to show the controls (previous, next, settings). Swipe to change photos. The app is in English and French, following the device language.
>
> Night mode ("Night" in the settings) blacks out the screen between two times, 23:00 and 07:00 by default.
