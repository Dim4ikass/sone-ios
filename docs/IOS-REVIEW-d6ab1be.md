# Sone iOS · Geräteprüfung vom 27.12.2026

## Vor den Änderungen

Auf dem per USB verbundenen iPhone lief Sone 1.0.21. Die Startseite wurde direkt am Gerät per Screenshot geprüft. Beim Scrollen waren Karten unter der Begrüßung erkennbar. Flow und Tagesmix wirkten fast einfarbig. Grundlage für die übrigen Ansichten waren die markierten Screenshots und beide Videos. Die fünf gefundenen Sone-Absturzberichte stammen vom 25.12. Die jüngste untersuchte Datei betrifft einen früheren Build.

Kostenloses go-ios 1.3.2 lokal eingerichtet. Diagnosetunnel nach der Prüfung geschlossen, lokale Kopien der Gerätedaten entfernt. Keine belastbaren Messwerte für Speicher, Bildrate oder CPU der App. Ohne signierten UI-Testtreiber war keine automatische Bedienung möglich.

## Änderungen

- Startseite mit stärkerer Unschärfe hinter der Begrüßung beim Scrollen. Künstlerbild bis unter die Systemleisten, mitziehender oberer Rand und kompakte Aktionen in einer Zeile. Bei Platzmangel bleiben Symbole mit Bedienungshilfen.
- Neon Glass im Hochformat mit Titel und Beginn der Unschärfe auf halber Höhe. Das quadratische Bild wird vor dem Zuschnitt vergrößert. Die Steuerung folgt weiter unten.
- Silk mit angeschnittener, rotierender Bildplatte und gebogener Fortschrittsanzeige. Der aktive Bereich folgt dem Bogen. Blockwelt verteilt größere Tasten über die verfügbare Breite.
- Frutiger Aero mit silberblauer Navigation, kompakter Anzeige, gleichmäßiger getönten Flächen und eigenen Mixrahmen.
- Je Design zwei feste Motive und ein animiertes Motiv. Eigene Fotos bleiben auswählbar. Ausgemusterte Vorgaben fallen auf das jeweilige Standardmotiv zurück. Animationen pausieren bei reduzierter Bewegung, Stromsparmodus oder inaktiver Szene.
- Mixkarten verwenden Künstlerbilder, Songcover und sieben lokale Fotomotive. Für die Bildqualität wurden direkte JPEG-Zuschnitte mit 720 × 720 Pixeln verwendet.

## Prüfungen

Beide Swift-Varianten mit und ohne iOS-26-APIs ergaben 0 Fehler und 0 Warnungen. 1.160 Swift-Prüfungen, 22 Datenbanktests, neun Connect-Servertests und beide lokalen Connect-Szenarien bestanden. Die Übersetzungsschlüssel stimmen in DE, EN und RU überein.

Die lokalen Swift-Prüfungen laufen unter Windows mit API-Stubs. Ein signierter Xcode-Build und Sichtprüfung der Änderungen auf dem iPhone stehen aus. Besonders wichtig sind das Wischen über den Plattenrand, das Lesen langer Titel und der Kontrast bei hellen Covern.

Connect wurde lokal mit synthetischen Testdaten, einem Test-Relay und der Windows-Befehlsverarbeitung geprüft. Abgedeckt sind unter anderem doppelte und veraltete Befehle, konkurrierende Warteschlangenänderungen, Übergabebestätigung und fehlende Titel. Echte Tonausgabe, Kopfhörerwechsel und Übergabe zwischen iPhone und PC bleiben ungeprüft.

## Bildquellen

[Unsplash-Lizenz](https://unsplash.com/license) · Die Fotos liegen im App-Paket. Die Anzeige benötigt keinen Abruf bei Unsplash.

- [MixPhoto0.jpg](https://images.unsplash.com/photo-1470229722913-7c0e2dbbafd3)
- [MixPhoto1.jpg](https://images.unsplash.com/photo-1470252649378-9c29740c9fa8)
- [MixPhoto2.jpg](https://images.unsplash.com/photo-1464822759023-fed622ff2c3b)
- [MixPhoto3.jpg](https://images.unsplash.com/photo-1519608487953-e999c86e7455)
- [MixPhoto4.jpg](https://images.unsplash.com/photo-1470770841072-f978cf4d019e)
- [MixPhoto5.jpg](https://images.unsplash.com/photo-1500530855697-b586d89ba3ee)
- [MixPhoto6.jpg](https://images.unsplash.com/photo-1514525253161-7a46d19cd819)
