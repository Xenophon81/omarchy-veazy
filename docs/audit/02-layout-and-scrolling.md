# Scrollen en grootteonderhandeling

## Nulmeting op de werkmap

De Nederlandse test gebruikte GNOME Shell 46.0, Mutter 46.2 en GTK 4.14.5 op Ubuntu 24.04.5. Weergaveschaal 1, tekstfactor 1,00 en 1,25. X11 draaide op een tijdelijk uitgepakte Xvfb met eigen bus. Wayland gebruikte een virtuele monitor. De metingen hebben geen betrekking op de actieve gebruikerssessie of op de prestaties van het fysieke NVIDIA-scherm.

Voor de nulmeting draaide een tijdelijke kopie van de testcode met extra logging en dezelfde productiebestanden. Na allocatie zijn de werkruimte, getransformeerde menucoördinaten, afmetingen van de kinderen, preferred height bij de toegewezen breedte en beide adjustments uitgelezen. Voor deze meetreeks werden sluiten en heropenen rechtstreeks aangeroepen. In de volledige regressietest worden klik en Escape afzonderlijk gecontroleerd. De privé-X11-opnamen komen van xwd op het geneste scherm. De GTK-bronnen waren vervangen door testdubbels.

### GNOME Shell

De getallen zijn inhoudshoogte / zichtbare hoogte in pixels van St.ScrollView, gemeten als upper / page_size met lower 0. De vaste kop staat erbuiten. Dezelfde korte pagina is apart gemeten na een langere pagina. Bij gelijke waarden was de verticale balk afwezig.

| Monitor en letterfactor | Sessies | Werkhoogte | Bediening | Planten | Instellingen | Over |
|---|---|---:|---:|---:|---:|---:|
| 1366×768 · 1,00 | X11 en Wayland | 736 | 632/568 | 404/404 | 1026/568 | 845/568 |
| 1920×1080 · 1,00 | X11 en Wayland | 1048 | 632/632 | 404/404 | 1026/880 | 845/845 |
| 1920×1080 · 1,25 | X11 en Wayland | 1040 | 632/632 | 404/404 | 1036/880 | 860/860 |
| 2560×1440 · 1,00 | Wayland | 1408 | 632/632 | 404/404 | 1026/1026 | 845/845 |
| 3840×2160 · 1,00 | Wayland | 2128 | 632/632 | 404/404 | 1026/1026 | 845/845 |

Bij 1080p en factor 1,00 waren losgekoppeld, één zoekresultaat en de lokale bevestigingskaart respectievelijk 731/731, 765/765 en 753/753. De kaart staat in dezelfde scrollinhoud. Er is geen afzonderlijke dialoog. Planten bevat twee informatiekaarten zonder keuzeknop of detailpagina. Verbergen van de andere pagina’s haalde hun hoogte daadwerkelijk uit de allocatie.

De geïnstalleerde Shell-bron uit `libshell-14.so` laat in `ui/panelMenu.js` zien dat PanelMenu.Button bij openen de werkhoogte minus menumarges omzet via de St-schaalfactor. BoxPointer positioneert het menu ten opzichte van de bron. Bij 1080p was het bovenliggende maximum 1022 px. De eigen regel in `extension.js:77` nam daarnaast de volledige primaire monitorhoogte gedeeld door de schaalfactor, minus 200, met een ondergrens van 240. De begrenzingen werken op verschillende niveaus. Met de vaste kop, padding en randen was het menu 994 px hoog, waarvan 880 voor inhoud. Het verwijderen van deze dubbele beperking alleen kan de 146 px overloop niet oplossen.

De pagina Instellingen bevat 17 zichtbare kinderen, 16 tussenruimtes van 13 px, zes rijen van 47 px inclusief 19 px verticale padding en drie editors van 81 px. Inhoud plus tabs en verbindingsknop vraagt ook bij 356 px volledige breedte 1026 px. De bestaande balk neemt 16 px eigen ruimte in. De gemeten breedte wordt dan 340 px. Bij deze tekst veroorzaakte die versmalling geen extra hoogte. Geen horizontale overloop gemeten. Bij lange meldingen en grotere letters kan de tekst opnieuw afbreken.

Een aparte proef gaf de onderste knop focus. Op 768p bleef hij onder het scherm op y=1109. Bij teruggaan naar Bediening bleef de oude scrollpositie begrensd tot 64 px. De oude test zette de waarde vooraf zelf op nul en kon dit missen.

### GTK4

De Gtk.ScrolledWindow bevat één automatisch aangemaakte Gtk.Viewport met de hoofd-Box. De Overlay in de boog verzorgt de tekstlaag en is geen extra scroller. De twee even brede kolommen bevatten een tekenvlak van 270 px, paneelpadding en gezamenlijke buitenmarges. GTK rekent in logische eenheden. De titelbalk en vensterranden nemen bij de geteste beginmaat 820×650 samen 55 px hoogte in.

| Bron of venstermaat op X11 | Tekst | Horizontaal | Verticaal |
|---|---:|---:|---:|
| Demo en Meekijken | 1,00 | 810/810 | 656/595 |
| GNOME bedienen met voorbeeldstatus | 1,00 | 810/810 | 658/595 |
| Demo en Meekijken | 1,25 | 810/810 | 676/595 |
| GNOME bedienen met voorbeeldstatus | 1,25 | 810/810 | 702/595 |
| Verkleind tot 540×480 | 1,00 | 692/530 | 677/425 |
| Vergroot tot 920×900 | 1,00 | 910/910 | 845/845 |

De inhoud vraagt bij het starten aantoonbaar meer dan de standaardmaat. Een overlaybalk kan daarbij tijdelijk onzichtbaar zijn. Het bereik en de onderaan ontbrekende bronvermelding blijven meetbaar. Horizontaal mocht het venster tot onder de minimummaat van de twee kolommen krimpen. De bronmelding kan door omslaan nog enkele regels hoogte toevoegen.

## Herstelontwerp en acceptatie

Laat het bestaande Shell-menu de werkruimte verdelen en de eigen St.ScrollView zo nodig krimpen. Houd de kop vast en de verticale balk naast de inhoud. Gebruik compactere rijen zonder kleinere letters of kleinere knoppen. Volg toetsenbordfocus en controleer dat een tabwissel en verdwijnende fouttekst opnieuw worden ingedeeld.

Laat GTK de natuurlijke hoogte doorgeven aan de vensterbeheerder en een bruikbare minimumbreedte afdwingen. Behoud de verticale automatische policy. Controleer of de langste bronmelding past, ook na wisselen. Verklein en vergroot het venster en vergelijk de werkelijke bereiken met de kindmaten. Scrollen moet mogelijk blijven bij een echt tekort. Een verborgen balk met overlopende of onbereikbare inhoud is een fout.

## Nameting op dezelfde schermmaten

### GNOME Shell

De vaste aftrek en de eigen minimumhoogte zijn verwijderd. PanelMenu berekent de begrenzing één keer voor het complete menu. De CSS is beperkt tot Veazy. Op Instellingen daalde de tussenruimte van 13 naar 5 px en de gezamenlijke verticale padding per schakelrij van 19 naar 6 px. De drie compacte editors, verbindingskaart en buitenmarges gebruiken eveneens minder verticale ruimte. Lettergroottes, kleuren, regelknoppen en de vaste kop blijven behouden. Een lege apparatenlijst en een lege updatemelding nemen geen ruimte meer in.

De tabel toont opnieuw de verticale inhoud en de zichtbare hoogte. Voor dezelfde monitorhoogte en tekstfactor gaven X11 en Wayland dezelfde Shell-metingen. Alle combinaties zijn gemeten met weergaveschaal 100%. Het aanpassen van de tekstfactor is een afzonderlijke proef. De CSS bevat ook expliciete lettergroottes in pixels. Daardoor veranderen sommige hoogtes nauwelijks.

| Monitor | Tekst | Bediening | Planten | Instellingen | Over | Instellingen met één zoekresultaat |
|---|---:|---:|---:|---:|---:|---:|
| 1366×768 | 1,00 | 592/592 | 396/396 | 770/610 | 756/610 | 875/610 |
| 1366×768 | 1,25 | 592/592 | 396/396 | 780/596 | 771/596 | 890/596 |
| 1920×1080 | 1,00 | 592/592 | 396/396 | 770/770 | 756/756 | 875/875 |
| 1920×1080 | 1,25 | 592/592 | 396/396 | 780/780 | 771/771 | 890/890 |
| 2560×1440 en 3840×2160 | 1,00 | 592/592 | 396/396 | 770/770 | 756/756 | 875/875 |
| 2560×1440 en 3840×2160 | 1,25 | 592/592 | 396/396 | 780/780 | 771/771 | 890/890 |

Op 1920×1080 bij 100% tekst meet het volledige menu op Instellingen 402×870 px. De onverbonden pagina vraagt 661 px, één resultaat 697 px, het lokale bevestigingsverzoek 709 px en een verouderde status 621 px. Ze passen volledig. Zes lange testnamen leiden op Instellingen tot 1216/922 en een foutmelding met 980 opeenvolgende letters op Over tot 1085/922. Na verwijderen van de melding en heropenen daalt dit weer naar 756/756. In de proeven met overloop neemt de balk 16 px naast de inhoud in. De horizontale adjustments blijven gelijk aan de zichtbare breedte.

Op 1366×768 blijft de inhoud bij overloop met toetsenbordfocus en handmatig scrollen bereikbaar. De vindknop komt volledig in beeld, ook na een focuswisseling vanaf de tabrij. Teruggaan naar de tabs scrolt omhoog. Een paginawissel of nieuw geopend menu onderbreekt de oude scrollanimatie en begint bovenaan. De bevestigingsknoppen zijn ook bij 125% tekst bereikbaar zonder eerst te scrollen. Bij dynamische meldingen en kleine schermen kan de rest van de pagina terecht scrollen.

### GTK4

Het venster behoudt 820 als voorkeursbreedte. GTK kiest de beginhoogte op basis van de omgeslagen tekst, de hoogste van drie bronmeldingen in één Gtk.Stack en de twee kolommen. Het venster heeft één verticale automatische scroller. Bij opnieuw meten wordt de natuurlijke hoogte doorgegeven. De vensterbeheerder bepaalt hoeveel ruimte werkelijk beschikbaar is.

| Meetpunt | Tekst | Venster of verzoek | Horizontaal | Verticaal |
|---|---:|---:|---:|---:|
| X11 zonder vensterbeheerder, drie bronnen | 1,00 | 820×687 incl. randen | 810/810 | 632/632 |
| X11 zonder vensterbeheerder, drie bronnen | 1,25 | 820×731 incl. randen | 810/810 | 676/676 |
| GNOME X11, drie bronnen | 1,00 | 820×678 | 820/820 | 632/632 |
| GNOME X11, drie bronnen | 1,25 | 820×722 | 820/820 | 676/676 |
| GNOME Wayland, drie bronnen | 1,00 | 820×675 | 820/820 | 629/629 |
| GNOME Wayland, drie bronnen | 1,25 | 820×723 | 820/820 | 677/677 |
| GNOME X11, overlay | 1,00 | 540×480 gevraagd, 707×480 gekregen | 707/707 | 651/434 |
| GNOME X11, klassieke balk | 1,00 | 707×480 | 692/692 | 651/434 |
| GNOME X11, weer groot op 1080p | 1,00 | 920×900 | 920/920 | 854/854 |

De nulmeting en GTK-beelden zijn zonder vensterbeheerder gemaakt. De GNOME-venstermaten komen uit de GTK-allocatie onder Mutter. Die maten verschillen door de vensterdecoratie. Op 768p bij 125% tekst past het startvenster onder de Shell-balk. Een vergroting naar 920×900 wordt door Mutter begrensd tot 920×728. De onderste link is ook bij 480 px vensterhoogte bereikbaar.

Een aanvullende proef met `set_overlay_scrolling(False)` vond een tekort dat bij de standaardoverlay verborgen bleef. Met horizontale policy NEVER rekende GTK 4.14.5 slechts 692 px als minimum en trok daar bij verkleinen nog 15 px af. Ook `min_content_width` hielp hier niet. De toepassing meet nu de minimuminhoud en de themabreedte van de balk bij de opbouw. Alleen de minimale breedte krijgt deze reserve. De verticale balk blijft automatisch. De test vergelijkt beide horizontale bereiken en controleert de laatste link na scrollen. Op zeer smalle schermen onder de minimumbreedte is een afzonderlijk ontwerp met één kolom nog te onderzoeken.

## Opnamen

De paneelkop toont nog 0.5.0. Beide metingen dateren van vóór de versieverhoging naar 0.6.0-alpha.1. De uitsneden zijn X11-opnamen met gesimuleerde gegevens op 1920×1080 bij tekstfactor 1,00. Beide opnamen per rij gebruiken hetzelfde uitsnedekader. De extra opname toont de toetsenbordfocus bij werkelijke overloop. De automatische regressie vergelijkt geometrie, bereik en zichtbaarheid. De test gebruikt geen vaste referentiepixels. Het fysieke NVIDIA-scherm is niet beoordeeld.

| Voor | Na |
|---|---|
| [![Instellingen met onbereikbare onderkant zonder scrollen](images/shell-voor.png)](images/shell-voor.png) | [![Instellingen inclusief de onderste knop](images/shell-na.png)](images/shell-na.png) |
| [![GTK-demo met de bronvermelding onder de vouw](images/gtk-voor.png)](images/gtk-voor.png) | [![GTK-demo met de bronvermelding in beeld](images/gtk-na.png)](images/gtk-na.png) |

[Instellingen op 1366×768 met focus op Vind mijn Veazy](images/shell-768-focus.png) · [Testcommando’s en beperkingen](03-stabilization-report.md)
