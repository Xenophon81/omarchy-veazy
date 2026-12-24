# Veazy voor macOS Sequoia

**Lokale preview 0.1.0 voor Intel** · 24 december 2026

Veazy staat rechts in de menubalk. Klik op het apparaaticoon om het paneel te openen. De app heeft geen hoofdvenster of Dock-icoon. Bij elke start zie je **82% · Demo**. Dit zijn voorbeeldgegevens. De demo kan zonder Python of Bluetooth worden gebruikt.

<p>
  <img src="images/macos-demo.png" width="320" alt="Donkere macOS-demo met de verwarming uit, een basisdoel van 185 °C en 82% gesimuleerde accu.">
  <img src="images/macos-boost.png" width="320" alt="Lichte macOS-demo met boost van 15 °C bovenop de basis van 185 °C en een effectief doel van 200 °C.">
</p>

## Je Veazy verbinden

1. Zet Bluetooth aan op de Mac. Zet je Veazy aan en houd hem dichtbij. De app communiceert via [Bluetooth](https://support.storz-bickel.com/hc/en-us/articles/38429817549329-S-B-Web-App-VEAZY), ook als de [USB-C-kabel voor het opladen](https://support.storz-bickel.com/hc/en-us/articles/38403042842257-Charging) aangesloten is.
2. Kies **Naar Bluetooth** onderaan het paneel. Het demopercentage verdwijnt. Klik vervolgens op **Zoek Veazy**. Bij de eerste keer kan macOS om Bluetooth-toegang vragen. Open het paneel opnieuw als het door de melding sluit.
3. Kies **Verbind** naast je eigen `S&B VZ`. Controleer eerst de accu, laadstatus en het basisdoel. Het apparaat kan al verwarmen. Verbinden vraagt gegevens op en wijzigt geen doel of verwarmingsmodus.
4. Met **Verbreek** beëindig je de verbinding. Daarna kun je terug naar de demo of opnieuw verbinden. Na de slaapstand vervalt de oude sessie.

**Escape, het kruisje en buiten het paneel klikken sluiten alleen het paneel.** De app blijft dan de status bijhouden. **Sluit app** stopt de app en haar achtergrondproces. De Veazy kan zelfstandig blijven verwarmen. Alleen **Uit** vraagt de verwarming uit te schakelen. Controleer het resultaat op het apparaat.

## Bediening

- Bewerk de basistemperatuur met de schuifregelaar of plus en min. Pas met **Toepassen** wordt de instelling verzonden. Een nieuwe basis start geen verwarming. Bij actieve verwarming kan het effectieve doel direct veranderen.
- **Verwarm**, **Boost**, **Superboost** en **Uit** sturen elk één expliciete modus. De boog toont het effectieve doel. Een gloed pulseert bij opwarmen, tenzij verminderde beweging is ingesteld. De gloed schat geen temperatuur of voortgang.
- Een onbekende meting blijft **Niet beschikbaar**. De op Linux waargenomen waarde `0x8000` is zo'n ontbrekende meting. Een ontbrekend of verouderd accupercentage verdwijnt ook bij gesloten paneel.
- **Instellingen** toont de beschikbare verhogingen, helderheid en schakelaars. Elke schakelaar werkt direct. Voor de getalvelden gebruik je **Pas toe**. De basis ligt tussen 40 en 210 °C. De twee verhogingen tellen elk apart bij de basis. Een effectief doel boven 210 °C blijft geblokkeerd.
- **Over** toont apparaatdetails, diagnostiek en bronvermelding. **Vind mijn Veazy** vraagt het apparaat te trillen en op te lichten.
- Bij een onzekere uitkomst blijven wijzigingen geblokkeerd tot je verbreekt en opnieuw verbindt. Eén expliciet uit-verzoek blijft mogelijk bij een nog bereikbare Veazy met geldige firmware. Het resultaat blijft dan onbevestigd. Er worden geen opdrachten herhaald.

## Installatie vanuit de broncode

De lokale build is getest met Xcode 26.3 en Python 3.14.8 op een Intel-Mac met macOS 15.8.4. Gebruik Python 3.11 of hoger. Voor Bluetooth installeert de setup [Bleak 3.0.2 en PyObjC 13.1](../platforms/macos/requirements.txt) in `~/Library/Application Support/Veazy/venv`. De Python-installatie waarop deze omgeving is gebaseerd moet beschikbaar blijven.

Voer in de projectmap uit voor een nieuwe installatie.

```bash
./scripts/setup-macos
./scripts/install-macos
open "$HOME/Applications/Veazy.app"
```

De installer weigert een bestaande app te overschrijven. Sluit de app en verplaats de oude kopie als je wilt bijwerken. Voor een demo volstaan de tweede en derde opdracht. De app installeert geen aanmeldonderdelen of achtergrondservices en downloadt bij het starten niets. De app is lokaal ondertekend en niet genotariseerd voor distributie.

Voor ontwikkeling kun je ook [Veazy.xcodeproj](../platforms/macos/Veazy.xcodeproj) openen en het schema **Veazy** op **My Mac** uitvoeren. Sluit eerst een eerder gestarte kopie. De scripts kiezen Xcode in `/Applications` zonder de globale `xcode-select` te veranderen. De bouwmap staat in `$TMPDIR/VeazyDerivedData` zodat Finder-metadata in een gesynchroniseerde Documenten-map de ondertekening niet verstoort.

## Als verbinden niet lukt

- **Geen toegang** — Controleer Systeeminstellingen → Privacy en beveiliging → Bluetooth. Controleer ook of Bluetooth op de Mac aan staat.
- **Geen resultaat** — Verbreek zo nodig eerst een verbinding met een andere app en zoek opnieuw. De Mac gebruikt een lokale UUID. Bij meerdere resultaten staat het laatste deel onder de naam.
- **Bluetooth-service ontbreekt** — Voer `./scripts/setup-macos` uit vanuit de projectmap en wissel terug naar de demo en daarna naar Bluetooth.
- **Onbevestigde status** — Controleer het apparaat zelf. Verbreek en verbind bewust opnieuw. Bij verbindingsverlies is de verwarmingsmodus onbekend.

## Architectuur en verificatie

De [AppKit-ingang](../platforms/macos/Veazy/VeazyApp.swift) gebruikt één `NSStatusItem` en een tijdelijke `NSPopover` met SwiftUI. De [Swift-client](../platforms/macos/Veazy/VeazyClient.swift) leeft langer dan het paneel. Hij gebruikt per Bluetooth-sessie één Python-proces, een eigen processessie en het gedeelde JSONL-contract v1. Het [transport](../backend/omarchy_veazy/transport.py) geeft het gevonden apparaat rechtstreeks aan [Bleak voor CoreBluetooth](https://bleak.readthedocs.io/en/latest/backends/macos.html). De naam, GATT-eigenschappen en firmwarecontroles blijven actief. De sleutel [NSBluetoothAlwaysUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription) is in het Nederlands en Engels aanwezig.

```bash
PYTHONPATH=backend PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests
./scripts/check-macos-client
./scripts/build-macos Debug
./scripts/check-macos-panel
```

De laatste opdracht opent kort het eigen paneel in een actieve macOS-sessie. Zorg voor ruimte voor een paneel van 364 × 568 punten en laat het tijdens de controle open. De test bewaart alleen de eigen paneelweergaven onder `dist/panel-tests/`. De test eindigt bij de inactieve Bluetooth-worker en start geen scan.

**Lokaal geslaagd** — 44 Python-tests, 79 Swift-controles, de imports van de Mac-dependencies, de native paneelproef en de bundelcontrole. De clienttests blokkeren Bleak-import en gebruiken een echte inactieve worker en een gesimuleerd transport. De paneelproef controleert onder meer concept en toepassen via klikken, boost, Escape, heropenen, uit, beide thema's en het wissen van de demo-accu bij moduswisseling. De weergaven zijn in het Nederlands en Engels bekeken.

**Nog te testen** — Toestemming bij de eerste echte scan via Finder, apparaatidentificatie, bevestigde live-status, slaapstand met fysieke verbinding, meerdere schermen en afzonderlijk gekozen apparaatwijzigingen. De statusproef verstuurt leesverzoeken via GATT-writes en ontvangt notifications. Dat verschilt van de [eerdere passieve Linux-observatie](HARDWARE_TESTS.md). Er is op macOS nog geen hardwaretest uitgevoerd.

Het menu-icoon is gebaseerd op het eigen [GNOME-symbool](../platforms/gnome/assets/veazy-symbolic.svg). Het appicoon is reproduceerbaar met `swift platforms/macos/MakeIcon.swift`. De app bevat [LICENSE](../LICENSE) en [NOTICE](../NOTICE). Onder **Over** staat de verwijzing naar [Reactive Volcano App by Tristan Teufel](https://github.com/firsttris/reactive-volcano-app).
