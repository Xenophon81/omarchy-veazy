<p align="center"><img src="assets/github-banner.svg" alt="Veazy — native bediening voor macOS, GNOME en Omarchy" width="100%"></p>

# Veazy voor Ubuntu, Omarchy en macOS

Bedien de Storz & Bickel Veazy vanuit de bovenbalk van **GNOME Shell 46**, het paneel van **Omarchy 4.5** of de menubalk van **macOS Sequoia**. Bekijk de accu, wijzig het basisdoel en schakel tussen verwarmen, boost en superboost.

## Eerste release voor macOS Sequoia · preview 0.1.0

De Veazy is nu ook te bedienen vanuit de menubalk van een **Intel-Mac**. Klik op het icoon voor je accustatus, de temperatuurboog en de knoppen voor verwarming, boost en superboost.

<p align="center">
  <img src="docs/images/macos-demo.png" width="300" alt="Veazy in donkere modus met demogegevens en de verwarming uit">
  <img src="docs/images/macos-boost.png" width="300" alt="Veazy in lichte modus met gesimuleerde boost">
</p>

**Beschikbaar als broncode.** Bouw de app lokaal met Xcode. De app start in demo. Kies **Naar Bluetooth → Zoek Veazy** om zelf je apparaat te selecteren. De Mac-interface is getest met gesimuleerde gegevens. De verbinding met een echte Veazy op macOS moet nog worden getest.

[Installeren op je Mac](docs/MACOS.md) · [Release notes](docs/RELEASE_NOTES.md) · [Xcode-project](platforms/macos/Veazy.xcodeproj)

**Vroege alpha · Veazy Desktop voor Ubuntu 24.04 LTS**

De nieuwe GTK4-app werkt naast de GNOME-widget. Je kunt offline oefenen, live meekijken en een wijziging voorstellen. De widget beheert de Bluetooth-verbinding en vraagt je elk voorstel te bevestigen.

<p align="center"><img src="docs/images/gnome-alpha.gif" width="880" alt="Nederlandstalige GNOME-widget met accustatus, pulserende opwarmboog, boost, superboost, planten, instellingen en een verzoek van een lokale app."></p>

*GNOME 46 op Wayland met gesimuleerde gegevens. De boog toont het effectieve doel. De echte temperatuur kan onbekend zijn.* [Bekijk een stilstaand beeld](docs/images/gnome-alpha.png)

## De alpha proberen

De alpha staat op **main**. De gepubliceerde v0.5.0 bevat de desktopkoppeling nog niet. De widget in deze bronversie toont ook 0.5.0. Je herkent de nieuwe versie aan **Instellingen → Delen met lokale apps**. De GTK4-app is Nederlandstalig en nog niet als Flatpak verpakt.

Start op Ubuntu 24.04 in de projectmap. De demo heeft geen Veazy of extensie nodig.

```bash
git clone https://github.com/Xenophon81/omarchy-veazy.git
cd omarchy-veazy
sudo apt install python3-gi python3-gi-cairo gir1.2-gtk-4.0
./scripts/veazy-desktop
```

| Stand | Wat kun je doen? |
| --- | --- |
| Demo | Probeer het basisdoel en de drie verwarmingsmodi met voorbeeldgegevens. |
| Meekijken | Volg nieuwe BlueZ-statusberichten van één verbonden Veazy. Dit werkt ook met de eerdere widget. |
| GNOME bedienen | Gebruik de widget uit dezelfde broncode. Activeer delen, sluit het paneel, doe een voorstel in de app en controleer het binnen 20 seconden in de widget. |

**Delen staat standaard uit.** Zolang je deelt, kunnen ook andere apps op je lokale sessiebus de beperkte apparaatstatus lezen en voorstellen doen. Kies alleen **Uitvoeren** voor je eigen gecontroleerde verzoek. [Installatie en bediening](docs/GNOME.md#veazy-desktop)

Temperatuurbediening, boost en superboost werken volgens een gebruikerstest op een fysieke Veazy. De nieuwe desktopkoppeling is alleen met simulatie getest. [Hardwarewaarnemingen en grenzen](docs/HARDWARE_TESTS.md)

## GNOME-widget installeren op Ubuntu 24.04

Voor de **alpha** voer je vanuit dezelfde projectmap het volgende uit.

```bash
sudo apt install python3-venv bluez
python3 scripts/gnome-extension update
bash scripts/setup-backend
```

De installer maakt een reservekopie van je bestaande widget. Wil je alleen de gepubliceerde widget, volg dan de [installatie uit een release](docs/GNOME.md#installeren-uit-een-release).

**Meld je af en opnieuw aan**, op zowel X11 als Wayland. Activeer vervolgens:

```bash
gnome-extensions enable veazy@xenophon81.github.io
```

Bij de eerste opening zoekt GNOME naar een Veazy. Bij één kandidaat probeert de widget te verbinden. Bij meerdere kies je zelf. Dit start geen verwarming. Onder **Instellingen → Verbindingsmodus** kun je terug naar Demo.

## Omarchy installeren

Voor Omarchy 4.5 met de officiële Quickshell-plugin-API:

```bash
omarchy plugin add https://github.com/Xenophon81/omarchy-veazy.git --enable
bash ~/.config/omarchy/plugins/io.github.xenophon81.veazy/scripts/setup-backend
```

De widget staat standaard rechts en opent een native Quickshell-paneel. Voor een lokale checkout: `bash scripts/install-local`. Die installer weigert een bestaande installatie te overschrijven. Update een Git-installatie met `omarchy plugin update io.github.xenophon81.veazy`; voer dependencysetup opnieuw uit als `requirements.txt` is gewijzigd.

De bronbestanden staan nu onder `platforms/omarchy/`; het officiële manifest blijft aan de repositoryroot voor bestaande Omarchy-installatie-URL's.

## Verbinden en bedienen

1. Klik op het Veazy-icoon. Kies zo nodig **Bluetooth**.
2. Als je nog geen verbinding hebt, kies **Zoek Veazy**, selecteer je `S&B VZ` en verbind.
3. Controleer de apparaatstatus. Een bewerkte temperatuur blijft een concept tot **Toepassen**. Verwarmen, stoppen, boost en superboost hebben afzonderlijke knoppen.

De bediening onderscheidt **basisdoel**, **effectief doel** en **gemeten temperatuur**. De Veazy geeft mogelijk geen echte temperatuurmeting door; dan staat er *Niet beschikbaar*. De oranje ring toont het effectieve doel, nooit een geschatte meting of verzonnen opwarmvoortgang.

Batterijpercentage verschijnt in het paneel en naast het balkicoon. In demo is het percentage als simulatie herkenbaar. Bij onbekende, verouderde of verbroken status verdwijnt het percentage. **Een verbroken verbinding betekent niet dat het apparaat is gestopt met verwarmen.**

Na een timeout of onduidelijke uitkomst zijn wijzigingen geblokkeerd tot een expliciete reconnect. Eén bewuste, zichtbaar onbevestigde heater-uit-opdracht blijft mogelijk. Opdrachten worden nooit automatisch herhaald of na een herstart opnieuw verstuurd.

## Functies en grenzen

| Onderdeel | Gedrag |
| --- | --- |
| Bediening | Basisdoel 40–210 °C; expliciet verwarmen/stoppen; boost/superboost met afzonderlijke offsets. |
| Effectief doel | Tijdelijk begrensd op 210 °C, ook bij wijzigen van offsets of basisdoel in actieve boost. |
| Instellingen | Alleen uitgelezen vibratie, helderheid, boost- en laadopties; geen fictieve algemene eco-bit. |
| Gegevens | Firmware, serienummer, runtime, laadtijd en ruwe diagnostiek. |
| Taal | Nederlands en Engels. GNOME en macOS volgen de systeemtaal. |
| Compatibiliteit | GNOME Shell 46 op Ubuntu 24.04, Omarchy 4.5 en de lokale Intel-preview voor macOS Sequoia. |
| Buiten scope | Firmware-updates, factory reset, andere apparaatmodellen en automatisch opnieuw verbinden na uitval. |

## Projectindeling en ontwikkeling

```text
platforms/macos/          native menubalkapp voor macOS 15 (AppKit / SwiftUI)
platforms/desktop/        GTK4-app voor Ubuntu (vroege alpha)
platforms/gnome/          native GNOME Shell 46-extensie (GJS / St / Cairo)
platforms/omarchy/        native Omarchy-interface (QML / Quickshell)
backend/omarchy_veazy/    gedeelde protocolcodec, controller, Bleak en JSONL-IPC
manifest.json            officiële Omarchy-pluginroot
scripts/                 backendsetup, installers, packaging en UI-controles
tests/                   protocol, fake transport, IPC en GNOME/QML-checks
docs/                    architectuur, hardwarebewijs en release notes
```

Op Linux blijven de Python-pakketnaam en venv-locatie `~/.local/share/omarchy-veazy/venv` behouden voor bestaande installaties. De Mac gebruikt `~/Library/Application Support/Veazy/venv`. Dependencies staan buiten de interfaces en worden alleen via expliciete setup geïnstalleerd. Dagelijks gebruik vereist geen roothelper, webserver of aangepaste brede Bluetoothrechten.

```bash
PYTHONPATH=backend python3 -m unittest discover -s tests -v
node tests/gnome/model.test.mjs
gjs -m tests/gnome/client.js
dbus-run-session -- gjs -m tests/gnome/desktop.js
/usr/bin/python3 tests/check-desktop.py
python3 scripts/gnome-extension build

# Geïsoleerde GNOME-tests, zonder Bluetooth (X11 gebruikt Xephyr):
python3 scripts/check-gnome-shell --session wayland
python3 scripts/check-gnome-shell --session x11

# Op een Omarchy-machine:
omarchy plugin validate .
python3 scripts/check-qml
```

GNOME-tests starten een eigen testshell met tijdelijke configuratie en sluiten die automatisch. Ze vervangen de actieve desktop niet. De Omarchy-laadtest vereist de daar geïnstalleerde shell en Quickshell; op Ubuntu is die niet beschikbaar.

Zie [release notes](docs/RELEASE_NOTES.md), [architectuur en onderzoeksbronnen](docs/PROJECT.md), [GNOME-installatie](docs/GNOME.md) en [bijdrage-instructies](AGENTS.md).

## Bronnen en licentie

Protocolport en visuele inspiratie: **[Reactive Volcano App by Tristan Teufel](https://github.com/firsttris/reactive-volcano-app)**, commit `9d773eff709d721e0e79b403ac2258ba5a851d6c`. De native interfaces, transport, IPC en controller bevatten eigen implementaties. Het GNOME-icoon is oorspronkelijke vectorillustratie; webassets en fonts zijn niet overgenomen.

[storz-rs van flakesonnix](https://github.com/flakesonnix/storz-rs), onderzocht op `07bf74be90b705eb3d2caa783542976b16c0f78a`, is een aanvullende protocolreferentie. Dat project vermeldt Veazy als nog niet op hardware getest. Er is geen Rust-code uit overgenomen en er is geen tweede backend toegevoegd.

Dit project blijft **AGPL-3.0-only**. [LICENSE](LICENSE) en [NOTICE](NOTICE) bevatten de volledige licentie en upstreamattributie; de native informatiepagina toont de vereiste credits. Onafhankelijk project, niet verbonden aan Storz & Bickel.
