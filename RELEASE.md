# Buff Bazaar veröffentlichen

## Vor dem ersten Upload (einmalig)
1. **Interface-Nummer prüfen:** Im Spiel `/dump select(4, GetBuildInfo())` eingeben und die Zahl in
   `BuffBazaar.toc` bei `## Interface:` eintragen (übernommen von Friendsmith: 16001).
2. **Live-Test:** `python tools/build_zip.py`, das Zip in `Interface\AddOns\` entpacken, mit
   `/console scriptErrors 1` spielen:
   - OneForAll öffnen → Tab mit dem Puzzle-Symbol → „Buffs & Verstärkungen“ und „Buff Bazaar – Einstellungen“
   - Auktionshaus öffnen → „AH scannen“ → Liste füllt sich
   - `/bazaar check <Link>` für ein paar Tränke und Rollen: stimmen Wirkung und Zahl?
3. **CurseForge-Projekt anlegen** (Kategorie Auction & Economy), optionale Abhängigkeit OneForAll - Forever,
   Lizenz The Unlicense (falls nicht in der Liste: Public Domain), Projektbild `assets/logo-400.png`, Beschreibung aus `CURSEFORGE.md`. Die **Projekt-ID** in `BuffBazaar.toc` eintragen: `## X-Curse-Project-ID: 123456`

## Automatisch über GitHub
1. CurseForge → Profil → *API Tokens* → Token erzeugen, auf GitHub unter
   *Settings → Secrets and variables → Actions* als `CF_API_KEY` speichern.
2. Für jede Version: `## Version:` in `BuffBazaar.toc` erhöhen, `CHANGELOG.md` ergänzen, committen und auf
   `main` pushen. Der Workflow sieht die neue Version, legt das Tag `v<Version>` selbst an und lädt hoch.
   (Ein von Hand gesetztes Tag `v*` oder *Actions → Release → Run workflow* geht auch.)

## Manuell
`python tools/build_zip.py` → `dist/BuffBazaar-<Version>.zip` auf der Projektseite hochladen.
