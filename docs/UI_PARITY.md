# Übertragung der iOS-Änderungen auf Android und Desktop

**Startseite vollständig mitscrollen lassen. Begrüßung und Profilbild wandern mit den Kacheln bis aus dem sichtbaren Bereich. Kein fester Header-Rest, keine leere reservierte Fläche nach dem Scrollen, keine Schnittkante unter der alten Titelposition, kein Blur und kein Ersatzschleier oben oder unten. Der anfängliche Sicherheitsabstand darf die Scrollfläche nicht begrenzen. Dieses bestätigte Verhalten bei späteren Design-, Layout-, Performance- oder Navigationsänderungen erhalten. Nur auf ausdrücklichen neuen Nutzerwunsch ändern.**

**Keine Fenster-in-Fenster-Optik. Auf allen Geräten und in allen Designs einschließlich Studio und Vorschauen hat jeder Bereich eine visuelle Ebene. Keine zweite sichtbare Außenkarte, Glasplatte, Kontur oder Schatten um bereits eigenständig gestaltete Elemente. Individuelle Kachelflächen erhalten. Zwischen den Startkacheln bleibt der Hintergrund sichtbar. Zusammengehörige normale Listenzeilen dürfen eine gemeinsame Karte haben. Bei visuellen Änderungen beide Plattformen dauerhaft auf diese Regression prüfen.**

**Querformat ausschließlich im vollständig geöffneten Hauptplayer erlauben. Für alle Designs inklusive Studio und alle Geräteklassen sonst Hochformat anfordern, auch bei Mini-Player, Tabs, Details, Einstellungen und separaten Menüs. Beim Minimieren oder Schließen sofort ins Hochformat zurückkehren. Keine Drehung erzwingen, keine globalen Einstellungen ändern. Systemgrenzen bei großen Displays und Mehrfensterbetrieb respektieren.**

Vor Freigabe den Weg von der Startseite über den vollständig geöffneten Player und dessen Drehung bis zur Rückkehr ins Hochformat prüfen. `python scripts/check_edges.py rotation` kontrolliert die Ausrichtungsregel. Für Aero und die übrigen Designs Startseite in Ruhe und nach dem Scrollen mit und ohne Mini-Player vergleichen. Die Zwischenräume müssen in der App und in der Designvorschau frei bleiben. `python scripts/check_edges.py tiles` prüft die Container zusätzlich.

**Freigabeprüfung 1 · Scrollfläche**

Alle sieben Designs mit langen Inhalten prüfen. Start, Suche und Bibliothek verwenden den Statusabstand innerhalb des Inhalts. In Ruhe liegen Bedienelemente im sicheren Bereich. Bei kleiner Bewegung verschieben sich Begrüßung (Studio-Filter), Avatar und erste Kachel gemeinsam. Weiterziehen, bis die Kopfzeile verschwunden ist und Kacheln ihre frühere Position erreichen. Am Ende die letzte Zeile über den schwebenden Leisten vollständig sichtbar machen. Umkehren und die identische Ausgangslage prüfen. Nur echte feste Detailaktionen dürfen eigenen Platz beanspruchen.

**Freigabeprüfung 2 · Scharfe Ränder**

Mit kontrastreichem Inhalt in Ruhe, bei kleinen und großen Bewegungen, Richtungswechsel und Navigation prüfen. Keine flächigen Filter, nativen Randeffekte, Abdunklungen, Verläufe oder Balken. Das gilt auch hinter und zwischen Mini-Player und Tab-Bar, über Cover und Vinyl sowie in Details, Menüs, Einstellungen, Designwahl, Import, Sheets, Lyrics, Warteschlange, EQ und Tempo. Persönliche Hintergründe und lokal auf ihre Form beschränkte Materialien erhalten. Bei Abweichung die Ursache klären und die Referenz nur nach ausdrücklicher Freigabe ändern.

Die folgende Spezifikation beschreibt den iOS-Stand. Die Umsetzung auf den beiden anderen Plattformen steht noch aus. Datenbank, Synchronisation, Kennungen, persönliche Bilder und gespeicherte Klangprofile bleiben unverändert.

## Cover und Kopfbereich

- [MixLook](../Sone/Features/Home/MixLook.swift) ordnet jedem Design zehn lokale [JPEG-Dateien](../Sone/MixArt) zu. Der Name lautet `Mix-{design}-{slot}.jpg`. Die Großschreibung zählt.
- Designs in der Auswahl sind `liquidGlass`, `scrapbook`, `blockworld`, `silk`, `aero` und `neon`. Alte Werte `aura` und `neumorphism` führen zu Silk, `swiss` und `milk` zu Neon.
- Die Slots 0–3 stehen für My Flow, Tag, Woche und Neuerscheinungen. Für nummerierte Mixe ab 1 gilt `4 + ((nummer - 1) % 6)`. Mix 1, 3, 6 und 7 ergeben 4, 6, 9 und 4.
- Android kann die unveränderten Namen in assets verwenden. Am PC die Dateien relativ zum installierten Ressourcenverzeichnis auflösen. Dekodierung im Hintergrund, begrenzter Cache nach Dateiname, verspätete Ergebnisse bei Designwechsel verwerfen. Ein Farbverlauf dient nur als Platzhalter.
- Im fertigen Paket alle 60 Dateien mit dem Quellbestand vergleichen. Anschließend offline im frisch gestarteten Release jede Karte auf sichtbaren Bildinhalt prüfen. Ein erfolgreicher Dateivergleich allein erkennt keine Darstellungsfehler.
- Start und Einstellungen behalten oben und unten klare Ränder. Die Anfangsposition berücksichtigt die Statusleiste. Die Startüberschrift verlässt mit den Kacheln den sichtbaren Bereich.

## Player und Equalizer

- [SeekBar](../Sone/Features/Player/SeekBar.swift) erlaubt den Start nur auf dem Positionsmarker. Zielbereich 44 × 44 logische Einheiten, Schwelle 4. Für Silk die Position auf dem Kreisbogen verwenden. Den Versatz beim Greifen erhalten. Abbruch und Tippen führen zu keinem Sprung. Beim Loslassen genau einen begrenzten Wert an die Audio-Engine geben. Tastatur und Screenreader behalten ihre eigenen Schrittaktionen.
- Beispiel mit Breite 320 und Fortschritt 75 %. Berührung bei x = 160 ignorieren. Bei x = 240 greifen und 80 nach links ziehen ergibt 50 %. Bei 250 greifen und ebenfalls 80 nach links ziehen ergibt dasselbe Ergebnis.
- [PlayerLayer](../Sone/Features/Player/PlayerLayer.swift) und [PlayerSheet](../Sone/Features/Player/PlayerSheet.swift) trennen Bewegung und Abdunklung vom Seiteninhalt. Android kann die Transformation in der Grafikschicht lesen, Desktop im Compositor. Keine Neuberechnung der Titellisten pro Fingerbewegung. Erst nach gültigem Abschluss die Hintergrundanimationen fortsetzen. Erneutes Greifen verwirft den vorherigen Abschluss.
- [Equalizer](../Sone/Features/Player/EqualizerScreen.swift) zeigt sieben Gruppen und den Vorverstärker. Zehn interne Bänder und Profilformat bleiben erhalten. Rote Rücksetztaste oben rechts, dünne Regler mit voller Bedienfläche. Auch mit langen deutschen und russischen Beschriftungen testen.

## Import und Abnahme

- [QuickAddImport](../Sone/Features/QuickAdd/QuickAddImport.swift) zeigt Link, Spotify, Apple Music, Titelliste und Audiodateien. [PlaylistLink](../Sone/Core/Network/PlaylistLink.swift) erkennt Profil-Links lokal. Ein Spotify-Profil öffnet die Exportify-Optionen. Es gewährt keinen Zugriff auf die Bibliothek. Öffentliche Playlist-Links laufen weiter über den Linkimport.
- Exportdatei vor dem Schreiben einlesen. Favoriten, einzelne Listen und alle Listen auswählen, Anzahl ausgewählter Titel aktualisieren, bei null Einträgen sperren. Leere Listen separat ausweisen. Bei Abbruch keine Änderungen. Testfälle mit CSV, ZIP, XML, ungültigen Dateien und identischen Listennamen durchführen.
- Die Abnahme erfolgt in Release-Builds. Zehnmal öffnen, schließen und zwischendurch abbrechen, mit aktivem und pausiertem Titel, animiertem Hintergrund und reduzierter Bewegung. Auf demselben Gerät vor und nach der Änderung die 95. Perzentile der Framezeiten, verpasste Frames und Speicher nach Wiederholungen erfassen. Android mit System Trace, Desktop mit dem plattformeigenen Profiler und iOS mit Instruments prüfen. Messwerte und Gerät dokumentieren. Auf Windows ausgeführte Swift-Tests messen keine iPhone-FPS.
