# Wijzigingslogboek

Belangrijke wijzigingen per versie, volgens [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) en [Semantic Versioning](https://semver.org/lang/nl/).

## Nog niet uitgebracht

## 0.6.0-alpha.1 - 2026-12-21 (concept)

Sinds v0.5.0 zijn de GTK4-app en de optionele GNOME-koppeling toegevoegd. Deze nieuwe functies rechtvaardigen een minorversie. De koppeling is experimenteel en alleen gesimuleerd getest. Daarom krijgt deze versie de aanduiding alpha.1. GNOME gebruikt afzonderlijk pakketnummer 6.

### Toegevoegd

- Veazy Desktop voor Ubuntu 24.04 start in Demo. Meekijken volgt bestaande BlueZ-berichten. Via de GNOME-koppeling kun je een doeltemperatuur of verwarmingsmodus voorstellen. Delen staat standaard uit. Elk voorstel vereist binnen twintig seconden lokale bevestiging in het paneel.
- Geïsoleerde grafische tests voor GNOME Shell 46 en GTK4 met instelbare resolutie en tekstfactor, controles op toetsenbordfocus, vensterformaat en scrollbereik, en optionele schermafdrukken.
- [Technische audit](docs/audit/01-engineering-audit.md), [metingen en beelden](docs/audit/02-layout-and-scrolling.md) en [testprocedure](docs/audit/03-stabilization-report.md).

### Gewijzigd

- GNOME bepaalt de beschikbare werkhoogte. De kop met sluitknop blijft zichtbaar en de inhoud volgt de toetsenbordfocus. De laad- en opwarmindicatie blijft gekoppeld aan de gemelde status.
- GTK4 gebruikt de natuurlijke inhoudshoogte, reserveert ruimte voor de langste bronmelding en houdt de twee kolommen bereikbaar bij verkleinen.
- De GNOME-updater vergelijkt genummerde alpha-, beta- en rc-versies en controleert pakketbestanden vóór vervanging. Gebruik voor de overstap vanaf v0.5.0 de [broninstaller](docs/GNOME.md#eenvoudig-bijwerken).

### Opgelost

- Onnodig verticaal scrollen bij Instellingen en in het GTK-startvenster op 1080p. Bij werkelijk ruimtegebrek blijft verticaal scrollen mogelijk, ook met grotere tekst.
- Achterblijvende scrollpositie na een tabwissel, onzichtbare focus en invoerproblemen bij statusupdates.
- Horizontale overloop naast een klassieke GTK-schuifbalk, ongeldige statusberichten en onvolledige opruiming bij sluiten.
- Ontbrekende Nederlandse en Engelse Omarchy-tekst tijdens het verbreken van de verbinding.

## [0.5.0] - 2026-11-30

### Gewijzigd

- GNOME zoekt bij de eerste paneelopening en probeert bij één kandidaat te verbinden. Bij meerdere kandidaten blijft handmatige selectie nodig.
- De laadindicator verschijnt alleen bij bevestigd laden.

Zie de [eerdere release notes](docs/RELEASE_NOTES.md) voor de voorgeschiedenis.

[0.5.0]: https://github.com/Xenophon81/omarchy-veazy/releases/tag/v0.5.0
