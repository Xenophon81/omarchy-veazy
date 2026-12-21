# GNOME-extensie op Ubuntu 24.04 LTS

## Paneel sluiten

Het kruisje in de vaste kop en Escape sluiten het paneel. De verbinding en verwarmingsmodus blijven ongewijzigd. Gebruik **Verbreek** voor de verbinding en **Uit** voor de verwarming. Bij onbekende accustand verdwijnt de accu-indicator.

De extensie richt zich op **GNOME Shell 46**, de shell van Ubuntu 24.04 LTS. De bediening is opgebouwd uit GNOME St/Clutter-componenten en Cairo; er is geen X11-specifieke code. X11 en Wayland gebruiken dezelfde extensie en BlueZ-backend.

## Installeren uit een release

1. Download `veazy@xenophon81.github.io.shell-extension.zip` van [GitHub Releases](https://github.com/Xenophon81/omarchy-veazy/releases).
2. Installeer met `gnome-extensions install <pad-naar-zip>`. Bij een update: `gnome-extensions install --force <pad-naar-zip>`.
3. Indien nodig: `sudo apt install python3-venv bluez`.
4. Voer expliciet `bash ~/.local/share/gnome-shell/extensions/veazy@xenophon81.github.io/scripts/setup-backend` uit.
5. Meld je af en opnieuw aan. Doe dit ook na een update; GNOME kan eerder geladen JavaScript-modules binnen dezelfde sessie bewaren.
6. Activeer met `gnome-extensions enable veazy@xenophon81.github.io`.

Op Wayland kan GNOME niet met Alt+F2 → `r` worden herstart. Afmelden/aanmelden is de gemeenschappelijke werkwijze voor beide sessietypen. Sluit of bewaar eerst je werk voordat je zelf afmeldt. De installer meldt je nooit automatisch af en herstart de shell niet.

De broninstaller is een alternatief:

```bash
python3 scripts/gnome-extension build
python3 scripts/gnome-extension install
bash scripts/setup-backend
```

Het pakket bevat alle extensiebestanden, de gedeelde Python-backend, de dependencieslijst en LICENSE/NOTICE. Het bevat geen venv, symlinks, tests, QML of downloads bij het aanmelden. De lokale installer bouwt niet impliciet; voer `build` ook na bronwijzigingen uit. Een vorige installatie wordt bewaard onder `~/.local/share/gnome-shell/veazy-extension-backups/`. Een reeds geladen versie blijft tot een nieuwe aanmeldsessie in het geheugen.

`XDG_DATA_HOME` wordt ondersteund voor zowel extensie als dependencysetup. Het bewaarde venv-pad is `$XDG_DATA_HOME/omarchy-veazy/venv` (standaard `~/.local/share/omarchy-veazy/venv`), zodat Omarchy en GNOME dezelfde dependencies kunnen gebruiken. De twee interfaces moeten niet tegelijk hetzelfde apparaat verbinden; er is geen inter-desktop-verbindingscoördinatie.

## Eenvoudig bijwerken

Vanaf 0.3.0 toont de paneelkop de **geladen versie**. Onder **Over** kies je
**Controleer op updates**. Een nieuwere GitHub-preview met een passend pakket
biedt **Update downloaden en installeren**. Dit controleert de SHA-256-digest en
pakketversie en bewaart de vorige installatie. Meld daarna af en opnieuw aan.
Het versienummer bovenaan blijft tot die tijd de geladen versie tonen.
Er zijn geen achtergrondcontroles of automatische downloads bij shellstart.
De updater raakt Bluetooth en apparaatinstellingen niet aan. Hij werkt alleen
de GNOME-installatie bij, niet de Omarchy-plugin of dependencies.


Vanuit de bijgewerkte broncode bouw en installeer je met één opdracht:

```bash
python3 scripts/gnome-extension update
```

Dit gebruikt de lokale broncode; haal nieuwe commits eerst bewust op met
`git pull --ff-only`. De opdracht downloadt geen dependencies, start geen worker
of shell en bewaart de vorige installatie als backup. Meld daarna zelf af en
opnieuw aan om de nieuwe JavaScript-modules te laden.

Onder **Over → Updates** opent de widget de nieuwste GitHub-release. Met de
hier toegevoegde updater kun je een gedownloade release installeren:

```bash
python3 ~/.local/share/gnome-shell/extensions/veazy@xenophon81.github.io/scripts/gnome-extension update ~/Downloads/veazy@xenophon81.github.io.shell-extension.zip
```

Gebruik bij een bestaande 0.2.0-installatie eerst `gnome-extensions install
--force <pad-naar-zip>`; die oudere versie bevat de updater nog niet. Bij een
ander `XDG_DATA_HOME` pas je het installatiepad aan. Bijwerken verandert de
apparaatinstellingen niet. Plan afmelden wanneer je klaar bent met de actieve
verbinding; afmelden bevestigt niet dat de verwarming uit is.

## Animatie en statuskleuren

Tijdens bevestigd opwarmen pulseert een oranje gloed rond de doelboog. Zodra het
apparaat doel-bereikt meldt, stopt de puls. Boost krijgt violet en een bewegend
buitenaccent, superboost roze. Een groene bewegende balk onder de accu geeft
bevestigd laden aan. De beweging volgt GNOME's animatievoorkeur en loopt alleen
terwijl het paneel open is. Bij veroudering of disconnect stopt zij direct.

De boog blijft het effectieve doel tonen, geen geschatte opwarmvoortgang. Zonder
gemeten temperatuur en met verwarming uit is de kleur neutraal: uit betekent
niet koud. Alleen een beschikbare meting onder 40 °C krijgt blauw; een meting
vanaf 40 °C oranje. Deze grens is een visuele keuze, geen aanraakveiligheidsgrens.
Modus en status blijven ook in tekst zichtbaar.

## Eerste gebruik

Bij de eerste opening van het paneel schakelt GNOME naar Bluetooth en zoekt eenmaal naar een Veazy. Bij één gevonden kandidaat probeert de extensie direct te verbinden; bij meerdere kandidaten kies je zelf. Bij geen resultaat kun je opnieuw zoeken. Demo blijft beschikbaar onder **Instellingen → Verbindingsmodus**. Automatisch zoeken of verbinden start de verwarming niet.

Bewerk het basisdoel met de invoer of plus/min; **Toepassen** is een aparte actie. **Verwarm**, **Uit**, **Boost** en **Superboost** sturen elk een absolute modus. Een doeltemperatuur instellen start geen verwarming. Instellingswijzigingen en de vindfunctie vragen eveneens een expliciete bediening.

Bij ongeldige invoer of een doel boven de tijdelijke effectieve grens geeft de
editor uitleg. Als een boost met het huidige basisdoel boven 210 °C zou uitkomen,
meldt de bediening dat je het basisdoel of de bijbehorende offset onder
Instellingen kunt verlagen. Deze interfacecontrole verandert de grens of de
nog niet op hardware gevalideerde boostsemantiek niet.

De temperatuurboog geeft uitsluitend het **effectieve doel** weer. Een Veazy-sentinel `0x8000` blijft een ontbrekende meting. Bij disconnect of veroudering verdwijnen het accupercentage en het bevestigde doel. Het apparaat kan zelfstandig blijven verwarmen.

Timeouts en onzekere resultaten worden zichtbaar; verdere mutaties blokkeren tot reconnect. Er is geen automatisch reconnecten, herstel van apparaatinstellingen of opnieuw afspelen van opdrachten. In een onzekere sessie kan één expliciete heater-uit-opdracht verstuurd worden; de uitkomst blijft onbevestigd.

## Probleemoplossing en uitschakelen

```bash
gnome-shell --version
gnome-extensions info veazy@xenophon81.github.io
journalctl --user -b --no-pager | rg -i 'veazy|gnome-shell'
gnome-extensions disable veazy@xenophon81.github.io
```

- **Extensie niet gevonden:** meld af/aan na installatie en controleer de mapnaam/UUID.
- **Andere GNOME-versie:** alleen 46 is gedeclareerd. Zet versiecontrole niet uit; nieuwere versies vragen eigen tests.
- **Backend stopt:** controleer dat de expliciete dependencysetup geslaagd is. Wissel Demo → Bluetooth om opnieuw een lege worker te starten; oude opdrachten worden niet herhaald.
- **Geen apparaat:** controleer Bluetooth in Ubuntu-instellingen, zet de Veazy aan en verbreek een eventuele verbinding met een andere app. Kies daarna opnieuw zoeken. Er worden geen algemene polkitregels of roothelpers toegevoegd.
- **Status onbevestigd:** verbreek de verbinding en verbind bewust opnieuw. Een late notification herstelt een onzekere commandosessie niet.

Verwijderen kan met `gnome-extensions uninstall veazy@xenophon81.github.io`. De aparte venv blijft bewaard en wordt ook door een eventuele Omarchy-installatie gebruikt.

## Uitgevoerde en open controles

De GNOME-client is getest met GJS 1.80.2 en de native interface met GNOME Shell 46.0 en Mutter 46.2. De geïsoleerde tests vervangen de eerste discovery, blokkeren Bleak-imports en gebruiken gesimuleerde apparaatgegevens. Ze controleren onder meer de bediening, veroudering, toetsenbordfocus, Escape, herhaald openen en het uitschakelen en opnieuw inschakelen van de extensie.

Gebruik `python3 scripts/check-gnome-shell --session x11 --size 1920x1080 --text-scale 1.25 --desktop --verbose` voor de volledige schermtest met grotere letters. X11 gebruikt bij voorkeur Xvfb. Xephyr vereist een bovenliggend X-scherm en kan afwijken van de gevraagde resolutie. Dan stopt de test met een foutmelding. Voeg `--screenshots MAP` toe voor PNG-opnamen van het paneel. X11 gebruikt daarvoor xwd, xwdtopnm en pnmtopng. De Wayland-test gebruikt de eigen screenshotfunctie van Shell. De [widgetdemo](images/gnome-alpha.gif) is eerder opgenomen onder virtueel Wayland.

Zie de [layoutmetingen](audit/02-layout-and-scrolling.md), het [stabilisatierapport](audit/03-stabilization-report.md) en de afzonderlijke [hardwarewaarnemingen](HARDWARE_TESTS.md). Nog te beoordelen zijn de fysieke NVIDIA-opstelling, de desktopkoppeling op hardware, instellingenwrites, schermlezers, fractionele schaling en meerdere monitoren. GNOME begrenst het paneel aan de hand van de werkruimte. Alleen de inhoud onder de kop scrolt als die ruimte te klein is.

## API-bronnen

- [GNOME-extensies maken (ES modules)](https://gjs.guide/extensions/development/creating.html)
- [GNOME Shell 46-portingnotities](https://gjs.guide/extensions/upgrading/gnome-shell-46.html)
- [Gio.Subprocess en asynchrone pipes](https://gjs.guide/guides/gio/subprocesses.html)
- Lokale GNOME-bronmodules gelezen via `gresource` uit `/usr/lib/gnome-shell/libshell-14.so`: `panelMenu.js`, `popupMenu.js`, `extensionSystem.js`, `shellDBus.js` en `screenshot.js`.

## Veazy Desktop

**v0.6.0-alpha.1 voor Ubuntu 24.04.** GNOME gebruikt pakketnummer 6 en toont 0.6.0-alpha.1 in de kop. Installeer voor de koppeling de extensie uit dezelfde checkout via de broninstaller hierboven. De desktopapp wordt apart gestart. Het releasepakket v0.5.0 mist de deelknop en de toenmalige updater herkent geen alpha-tags. De nieuwe updater herkent ook genummerde alpha-, beta- en rc-versies en slaat conceptreleases over.

Start vanuit de projectmap met `./scripts/veazy-desktop` op Ubuntu 24.04 met systeem-Python, python3-gi, python3-gi-cairo en gir1.2-gtk-4.0. De broninstaller maakt geen menusnelkoppeling voor de desktopapp. Start na een widgetupdate een nieuwe aanmeldsessie om de nieuwe JavaScript-modules te laden.

- **Demo** werkt zonder verbinding. Het getal in de boog is het effectieve doel.
- **Meekijken** volgt via BlueZ alleen nieuwe statusberichten van precies één verbonden Veazy. Verbind eerst via de widget. Een tweede BLE-verbinding is niet nodig. Na 2,5 seconden zonder nieuw bericht verdwijnt de weergave.
- **GNOME bedienen** vereist de widget uit deze broncode. Verbind via de widget, kies Instellingen → Delen met lokale apps en sluit het paneel. Lokale apps op dezelfde sessiebus kunnen nu status lezen en voorstellen sturen. Controleer in de app eerst de waarden. Kies een opdracht en open het paneel binnen twintig seconden. Kies alleen Uitvoeren als je het verzoek zelf hebt gedaan en de waarden kloppen. Controleer de uitkomst in de widget. Delen stoppen schakelt de koppeling uit.

De app en het paneel sluiten verandert de verwarmingsmodus niet. Onbekend betekent niet uit. Gebruik bij een onzekere uitkomst de widget voor de verbindingsstatus en expliciete uit-opdracht.
