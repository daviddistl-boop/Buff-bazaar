# Potion Picker veröffentlichen

## Vor dem ersten Upload (einmalig)
1. **Interface-Nummer prüfen:** Im Spiel `/dump select(4, GetBuildInfo())` eingeben und die Zahl in
   `PotionPicker.toc` bei `## Interface:` eintragen (übernommen von Friendsmith: 16001).
2. **Live-Test:** `python tools/build_zip.py`, das Zip in `Interface\AddOns\` entpacken, mit
   `/console scriptErrors 1` spielen:
   - OneForAll öffnen → Tab mit dem Puzzle-Symbol → „Tränke & Rollen“ und „Potion Picker – Einstellungen“
   - Auktionshaus öffnen → „AH scannen“ → Liste füllt sich
   - `/potionpicker check <Link>` für ein paar Tränke und Rollen: stimmen Wirkung und Zahl?
3. **CurseForge-Projekt anlegen** (Kategorie Auction & Economy), optionale Abhängigkeit OneForAll - Forever,
   Lizenz MIT. Die **Projekt-ID** in `PotionPicker.toc` eintragen: `## X-Curse-Project-ID: 123456`

## Automatisch über GitHub
1. CurseForge → Profil → *API Tokens* → Token erzeugen, auf GitHub unter
   *Settings → Secrets and variables → Actions* als `CF_API_KEY` speichern.
2. Für jede Version: `## Version:` in `PotionPicker.toc` erhöhen, `CHANGELOG.md` ergänzen, committen, dann
   `git tag v0.1.0` und `git push --tags`.

## Manuell
`python tools/build_zip.py` → `dist/PotionPicker-<Version>.zip` auf der Projektseite hochladen.
