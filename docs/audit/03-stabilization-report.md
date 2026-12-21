# Stabilisatierapport van 21 december 2026

De twee ongewenste verticale schuifbalken zijn gereproduceerd en verholpen in de virtuele doelopstelling. Op 1920×1080 met 100% tekst past **Instellingen van 770 px** volledig in het GNOME-menu. Voorheen was 880 px beschikbaar voor 1026 px inhoud. De GTK-demo heeft nu **632 px voor 632 px** in plaats van 595 px voor 656 px. Ook bij 125% tekst passen beide. Op 1366×768 en bij lange meldingen blijft noodzakelijk scrollen mogelijk.

Zie de [technische audit met vindplaatsen en risico’s](01-engineering-audit.md) en de [metingen met voor- en na-opnamen](02-layout-and-scrolling.md). Het doelplatform met fysieke NVIDIA-uitvoer is nog niet gevalideerd.

## Reikwijdte

Uitgangspunt was `9134b9a` met de al aangepaste marge en schuifbalk naast de inhoud. De test verwacht de balk alleen bij overloop en controleert of de onderste knop bereikbaar is. Onderstaande aantallen horen bij de audit vóór de versieverhoging.

Alle desktopproeven gebruikten tijdelijke configuraties, testdubbels en gesimuleerde gegevens. De actieve Shell werd niet herstart. Er is geen extensie in de gebruikerssessie geïnstalleerd of geactiveerd. Tijdens de audit zijn geen fysieke scan, verbinding of apparaatopdracht uitgevoerd. De Bluetooth-backend, temperatuurgrenzen, eerste discovery bij normaal gebruik en vereiste lokale bevestiging zijn ongewijzigd.

## Herstelde oorzaken en bestanden

| Bevinding | Wijziging | Bestanden |
|---|---|---|
| L1, L3 | Een tweede hoogtebeperking bovenop PanelMenu en te veel verticale ruimte veroorzaakten overloop. Het menu gebruikt nu de werkruimte van Shell. De vaste kop blijft bereikbaar. De native scrollfunctie volgt de toetsenbordfocus en een andere pagina start bovenaan. Lege rijen verdwijnen en lange apparaatnamen breken af binnen de beschikbare breedte. | `platforms/gnome/extension.js`, `platforms/gnome/stylesheet.css` |
| H1 | De eerdere Clutter-meldingen traden op bij het bijwerken van het invoerveld zonder invoerfocus. Het interne tekstobject is nu alleen bewerkbaar met focus en beschikbare bediening. Gelijke tekst wordt niet opnieuw ingesteld en een actief concept blijft intact. De meldingen zijn in de nameting verdwenen. De precieze interne Clutter-oorzaak blijft onzeker. | `platforms/gnome/extension.js` |
| L2, L5, D2 | De vaste vensterhoogte en ontoereikende minimumbreedte zijn vervangen door natuurlijke hoogte en een gemeten minimum inclusief klassieke balk. De hoogste bronmelding bepaalt de ruimte voor alle drie de modi. Sluiten ruimt timer, koppeling en CSS-provider eenmaal op. | `platforms/desktop/app.py` |
| D1 | De optionele statusbrug gaf willekeurige JSON door aan de weergave. Een ongeldige vorm, ontbrekende velden, ongeldige typen en waarden buiten de bestaande bereiken leveren nu een lege status op. De lege status en ontbrekende meetwaarden blijven toegestaan. | `platforms/desktop/link.py` |
| P1, P2 | De installer controleert de vereiste runtimebestanden en de metadata vóór vervanging. Een oud pakket zonder desktopimport blijft bruikbaar. De updater slaat onbruikbare releasegegevens over. | `scripts/gnome-extension`, `tests/test_gnome_package.py`, `tests/test_gnome_updates.py` |
| L4 | De test meet werkelijk toegewezen ruimte, toetsenbordfocus, de laatste knop, de beide assen en de venstergrenzen. Resolutie, tekstfactor, X11-opnamen en een GTK-run zijn instelbaar. JavaScript-fouten en kritieke Clutter-meldingen laten de run mislukken. | `scripts/check-gnome-shell`, `tests/gnome/shell/extension.js`, `tests/check-desktop.py` |
| T2 | Beide Omarchy-catalogi vertalen de toestand tijdens verbreken. De nieuwe test doorloopt de gedeelde toestanden. | `platforms/omarchy/i18n/en.json`, `platforms/omarchy/i18n/nl.json`, `tests/gnome/model.test.mjs` |
| Documentatie | Actuele instructies, beslissingen, audit en vijf echte uitsneden van gesimuleerde tests. | `README.md`, `docs/GNOME.md`, `docs/PROJECT.md`, de drie rapporten in `docs/audit/` en de PNG’s in `docs/audit/images/` |

## Uitgevoerde controles

Ubuntu 24.04.5 LTS, GNOME Shell 46.0, Mutter 46.2, GJS 1.80.2, GTK 4.14.5 en Python 3.12.3. X11 gebruikte Xvfb uit een tijdelijk uitgepakt Ubuntu-pakket. Wayland gebruikte een virtuele monitor. De tests zetten `LIBGL_ALWAYS_SOFTWARE=1`. Gecontroleerd zijn de door Shell gemelde monitor, de werkruimte, tekstfactor en GTK-tekstresolutie. Op 768p en 1080p zijn per combinatie negen Shell-schermen opgenomen. Op 1440p en 2160p zijn de daadwerkelijke allocaties gecontroleerd zonder opnamen.

| Offline controle | Resultaat |
|---|---|
| Python unittest | 45 geslaagd, inclusief protocol, transportdubbels, controller, timeouts, JSONL, subprocessen, installatie en updates |
| JavaScript-modellen en vertalingen | 7 geslaagd |
| GJS-client en eigen D-Bus-sessie | 25 clientcontroles geslaagd en `BRIDGE_OK` |
| Pakket en scripts | ZIP gebouwd en met unzip gecontroleerd. Pakketten uit de tags v0.2.0, v0.3.0 en v0.5.0 geïnstalleerd in tijdelijke XDG-mappen. Drie Bash-scripts en de sh-starter slagen voor syntaxcontrole. |
| Omarchy | Het afzonderlijke officiële validatiescript op revisie `197f5ede68d044ad15ad6ccef4b6a2ab0fca92a1` slaagt. Omarchy en Quickshell ontbreken. Native validatie, laden en QML-regressies blijven open. |
| GNOME en GTK | De matrix hieronder gebruikt de Nederlandse interface. Een extra X11-run van 1280×1000 met Engelse Shell-teksten slaagde met 96 controles. De GTK-app heeft Nederlandse teksten. |

| Monitor | X11 · 100% tekst | X11 · 125% | Wayland · 100% | Wayland · 125% |
|---|---:|---:|---:|---:|
| 1366×768 | ✓ 105 | ✓ 105 | ✓ 105 | ✓ 105 |
| 1920×1080 | ✓ 97 | ✓ 97 | ✓ 97 | ✓ 97 |
| 2560×1440 | ✓ 95 | ✓ 95 | ✓ 95 | ✓ 95 |
| 3840×2160 | ✓ 95 | ✓ 95 | ✓ 95 | ✓ 95 |

Alle zestien combinaties slaagden, inclusief de GTK-test. Een lange gecombineerde opdracht werd tijdens de Wayland-reeks onderbroken. De resterende tests zijn opnieuw uitgevoerd. De zestien eindlogs bevatten geen JavaScript-fouten, Python-tracebacks of kritieke Clutter-meldingen. Na de laatste run waren er geen processen met de tijdelijke Shell-testconfiguratie meer. Van de 72 Shell-opnamen is een selectie handmatig beoordeeld, waaronder Instellingen, Bediening, Planten, de verbroken verbinding en de lokale bevestigingskaart. De afzonderlijke GTK-opnamen zijn daarnaast bekeken.

De aantallen per sessie variëren met het aantal zichtbare balken. Iedere run omvat ook een aparte GTK-test met beide bronkoppelingen vervangen. De tests openen en sluiten het paneel herhaaldelijk, gebruiken virtuele toetsen en een aanwijzer, schakelen tussen pagina’s, testen knop en Escape, wisselen animatievoorkeuren, verwijderen en herladen de indicator en controleren de afbouw van timers. De app wisselt van bron, verwerkt verouderde gegevens, verkleint en vergroot het venster en opent opnieuw. Gemeten zijn de standaardoverlay en een expliciet niet-overlappende GTK-balk. Planten bevat twee informatiekaarten. De lokale bevestiging is een kaart in het paneel. Er bestaat geen afzonderlijk selectievenster of bevestigingsdialoog.

### Hercontrole voor v0.6.0-alpha.1

De langere versienaam paste aanvankelijk niet naast de laadindicator. De kop gebruikt voor previews nu een compactere titel. Een extra test controleert of de volledige tekst zichtbaar blijft. Alle zestien combinaties slaagden opnieuw, met respectievelijk 106, 98, 96 en 96 controles per schermmaat en dezelfde scrollbereiken op Instellingen. De vijf auditbeelden tonen de eerdere versienaam.

Met de extra controles op versieconsistentie en sortering van previews slagen 47 Python-tests. Ook de zeven JavaScript-tests, 25 GJS-controles, de D-Bus-test en de pakketcontrole zijn opnieuw uitgevoerd en geslaagd. De fysieke en native beperkingen hieronder blijven gelden.

## Logboek en resterende risico’s

- **T1, laag.** De afzonderlijke syntaxcontroles en JavaScript-modeltests zijn lokaal uitgevoerd. De workflowwijziging voor GitHub Actions blijft buiten deze PR.

- **S1, hoog.** In een proef met FakeTransport accepteerde de Python-controller in één onzekere sessie twee afzonderlijk aangevraagde uit-opdrachten. Beide uitkomsten bleven onbekend. Er was geen automatische herhaling. De GNOME-client beperkt verzoeken wanneer de status al verouderd is. Dezelfde blokkade ontbreekt in de controller en de Omarchy-service. Dit veiligheidsbeleid is expliciet buiten de wijziging gehouden.
- **S2, hoog.** De Omarchy-service gebruikt de vorige snapshot als basis en heeft geen lokale leeftijdscontrole als er geen verzoek loopt. De bron laat zien hoe een vastgelopen worker oude waarden zichtbaar kan laten. Native reproductie vereist een Omarchy-host.
- **H2–H4.** In een synthetische proef kon een oud antwoord na InterfacesRemoved de geselecteerde paden herstellen. Bij omgekeerde volgorde bleven ze leeg. De weergave bleef in beide proeven leeg. Of BlueZ die volgorde levert en daarna oude gegevens zou tonen is onbevestigd. Ook de gevolgen van zeer veel onderbrekingsverzoeken, een blokkerende stdout-lezer of een hangende notificatiestart zijn niet op hardware vastgesteld.
- **H5.** Bij een mislukte rescan na kopiëren weigert de lokale Omarchy-installer terecht te overschrijven. Controleer op de Omarchy-host de kopie in `~/.config/omarchy/plugins/io.github.xenophon81.veazy/` en de geregistreerde plugins. Herstel de shell, voer zo nodig `omarchy-shell shell rescanPlugins` uit en beheer de bestaande kopie via het pluginbeheer. Behoud de configuratiebackup en gedeelde venv. Automatisch terugdraaien na een mogelijk gedeeltelijke activatie is niet ingevoerd.
- **T3, H6 en systeemmeldingen.** De Shell-log meldt de verplaatste Gio.UnixOutputStream bij het sluiten van stdin in `platforms/gnome/backend.js:270`. Een proef met een GioUnix-import verholp dit niet. De melding over UnixInputStream heeft ook een stack in Shell zelf. Tijdens de GTK-test onder X11 zijn er waarschuwingen over tijdstempels en over allocatie van MetaWindowActorX11 en MetaSurfaceActorX11. De relatie met het virtuele scherm moet nog worden vastgesteld. Ook systemd, portals, PipeWire en bij parallelle proeven inotify gaven waarschuwingen. Deze tests zijn geen bewijs dat een reguliere gebruikerssessie vrij van waarschuwingen is.

## Zelf controleren zonder Bluetooth

Voer vanuit de checkout op de GNOME 46-testmachine de volgende opdrachten uit. De grafische tests gebruiken een eigen D-Bus en tijdelijke XDG-mappen. Voor exacte X11-maten is Xvfb aanbevolen. De X11-opnamen gebruiken xwd en Netpbm. De GTK-test gebruikt de Ubuntu-systeeminterpreter en de [GTK-afhankelijkheden](../GNOME.md#veazy-desktop).

```bash
PYTHONPATH=backend python3 -m unittest discover -s tests -v
node tests/gnome/model.test.mjs
gjs -m tests/gnome/client.js
dbus-run-session -- gjs -m tests/gnome/desktop.js

out=$(mktemp -d)
LANGUAGE=nl python3 scripts/check-gnome-shell --session x11 --size 1920x1080 \
  --text-scale 1.0 --desktop --verbose --screenshots "$out/1080"
LANGUAGE=nl python3 scripts/check-gnome-shell --session x11 --size 1366x768 \
  --text-scale 1.25 --desktop --verbose --screenshots "$out/768"
printf 'Opnamen in %s\n' "$out"
```

1. Bekijk `settings.png` op 1080p. De helderheidseditor en vindknop horen direct in beeld te staan. Controleer op 768p `settings-bottom.png`. De vaste kop, de balk naast de tekst en de focusrand van de onderste knop moeten zichtbaar zijn.
2. Controleer de plantenkaarten en de knoppen Weigeren en Uitvoeren op `plants.png` en `request.png`. Vergelijk de regels `VEAZY_LAYOUT` en `GTK_LAYOUT` met [de metingen](02-layout-and-scrolling.md). Bij echte overloop is upper groter dan page_size. Horizontaal moeten beide gelijk zijn.
3. Herhaal met `--session wayland`, de overige maten en beide tekstfactoren. Kies per opname een eigen map. Controleer het volledige log op waarschuwingen, `GTK_OK` en `VEAZY_SHELL_OK`.
4. Open desgewenst `./scripts/veazy-desktop` en blijf in **Demo**. Verklein tot de verticale balk verschijnt, scrol naar de bronvermelding en vergroot opnieuw. De horizontale balk hoort afwezig te blijven. Voor deze offline proef volstaat de geïsoleerde Shell. Het openen van de geïnstalleerde widget kan echte discovery starten.

## Volgende prioriteiten

1. Leg met afzonderlijke fake-transporttests het gewenste aantal expliciete uit-verzoeken vast, inclusief de opdracht die zelf een timeout veroorzaakt en de eerste opdracht na reconnect. Beoordeel een beleidswijziging afzonderlijk.
2. Test op Omarchy het stilvallen en hervatten van een worker, gedeeltelijke snapshots en meerdere monitoren. Controleer ook een onderbroken installatie met de echte pluginmanager.
3. Valideer op Ubuntu/Xorg met de beoogde NVIDIA-driver in een aparte testsessie, met dezelfde offline testdubbels. Controleer vensterwijzigingen, de compositorwaarschuwingen, focus, schermlezer, themawissel en meerdere schermen. Test fractionele schaling apart van grotere tekst.
4. Voeg duurproeven voor geheugengebruik en workerafbouw toe en meet IPC-tegendruk en vertraagde D-Bus-antwoorden. De huidige cycli en broncontroles sluiten een langzaam lek niet uit.
