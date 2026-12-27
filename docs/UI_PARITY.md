# Übertragung der iOS-Änderungen auf Android und Desktop

Die folgende Spezifikation beschreibt den iOS-Stand. Die Umsetzung auf den beiden anderen Plattformen steht noch aus. Datenbank, Synchronisation, Kennungen, persönliche Bilder und gespeicherte Klangprofile bleiben unverändert.

## Cover und Kopfbereich

- [MixLook](../Sone/Features/Home/MixLook.swift) ordnet jedem Design zehn lokale [JPEG-Dateien](../Sone/MixArt) zu. Der Name lautet `Mix-{design}-{slot}.jpg`. Die Großschreibung zählt.
- Designs in der Auswahl sind `liquidGlass`, `scrapbook`, `blockworld`, `silk`, `aero` und `neon`. Alte Werte `aura` und `neumorphism` führen zu Silk, `swiss` und `milk` zu Neon.
- Die Slots 0–3 stehen für My Flow, Tag, Woche und Neuerscheinungen. Für nummerierte Mixe ab 1 gilt `4 + ((nummer - 1) % 6)`. Mix 1, 3, 6 und 7 ergeben 4, 6, 9 und 4.
- Android kann die unveränderten Namen in assets verwenden. Am PC die Dateien relativ zum installierten Ressourcenverzeichnis auflösen. Dekodierung im Hintergrund, begrenzter Cache nach Dateiname, verspätete Ergebnisse bei Designwechsel verwerfen. Ein Farbverlauf dient nur als Platzhalter.
- Im fertigen Paket alle 60 Dateien mit dem Quellbestand vergleichen. Anschließend offline im frisch gestarteten Release jede Karte auf sichtbaren Bildinhalt prüfen. Ein erfolgreicher Dateivergleich allein erkennt keine Darstellungsfehler.
- Start und Einstellungen verwenden denselben oberen Verlauf und dieselbe Berechnung für Fensterkante, Statusleiste und Überschrift. Nur die Überlagerung reagiert auf die Scrollposition. Bei reduzierter Transparenz Kontrast erhalten. Direkt am oberen Rand, beim Scrollen und nach Rückkehr vom Player vergleichen.

## Player und Equalizer

- [SeekBar](../Sone/Features/Player/SeekBar.swift) erlaubt den Start nur auf dem Positionsmarker. Zielbereich 44 × 44 logische Einheiten, Schwelle 4. Für Silk die Position auf dem Kreisbogen verwenden. Den Versatz beim Greifen erhalten. Abbruch und Tippen führen zu keinem Sprung. Beim Loslassen genau einen begrenzten Wert an die Audio-Engine geben. Tastatur und Screenreader behalten ihre eigenen Schrittaktionen.
- Beispiel mit Breite 320 und Fortschritt 75 %. Berührung bei x = 160 ignorieren. Bei x = 240 greifen und 80 nach links ziehen ergibt 50 %. Bei 250 greifen und ebenfalls 80 nach links ziehen ergibt dasselbe Ergebnis.
- [PlayerLayer](../Sone/Features/Player/PlayerLayer.swift) und [PlayerSheet](../Sone/Features/Player/PlayerSheet.swift) trennen Bewegung und Abdunklung vom Seiteninhalt. Android kann die Transformation in der Grafikschicht lesen, Desktop im Compositor. Keine Neuberechnung der Titellisten pro Fingerbewegung. Erst nach gültigem Abschluss die Hintergrundanimationen fortsetzen. Erneutes Greifen verwirft den vorherigen Abschluss.
- [Equalizer](../Sone/Features/Player/EqualizerScreen.swift) zeigt sieben Gruppen und den Vorverstärker. Zehn interne Bänder und Profilformat bleiben erhalten. Rote Rücksetztaste oben rechts, dünne Regler mit voller Bedienfläche. Auch mit langen deutschen und russischen Beschriftungen testen.

## Import und Abnahme

- [QuickAddImport](../Sone/Features/QuickAdd/QuickAddImport.swift) zeigt Link, Spotify, Apple Music, Titelliste und Audiodateien. [PlaylistLink](../Sone/Core/Network/PlaylistLink.swift) erkennt Profil-Links lokal. Ein Spotify-Profil öffnet die Exportify-Optionen. Es gewährt keinen Zugriff auf die Bibliothek. Öffentliche Playlist-Links laufen weiter über den Linkimport.
- Exportdatei vor dem Schreiben einlesen. Favoriten, einzelne Listen und alle Listen auswählen, Anzahl ausgewählter Titel aktualisieren, bei null Einträgen sperren. Leere Listen separat ausweisen. Bei Abbruch keine Änderungen. Testfälle mit CSV, ZIP, XML, ungültigen Dateien und identischen Listennamen durchführen.
- Die Abnahme erfolgt in Release-Builds. Zehnmal öffnen, schließen und zwischendurch abbrechen, mit aktivem und pausiertem Titel, animiertem Hintergrund und reduzierter Bewegung. Auf demselben Gerät vor und nach der Änderung die 95. Perzentile der Framezeiten, verpasste Frames und Speicher nach Wiederholungen erfassen. Android mit System Trace, Desktop mit dem plattformeigenen Profiler und iOS mit Instruments prüfen. Messwerte und Gerät dokumentieren. Auf Windows ausgeführte Swift-Tests messen keine iPhone-FPS.
