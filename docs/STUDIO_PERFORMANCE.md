# Sone Studio auf dem iPhone prüfen

## Voraussetzungen

Studio steht in der Designauswahl neben den sechs klassischen Designs. Für Messungen eine optimierte Konfiguration auf einem echten iPhone am Mac verwenden. Die Windows-Prüfung mit Framework-Stubs kann weder Bildrate noch Energieverbrauch belegen.

Mit derselben lokalen Testbibliothek und demselben Titel pro Gerät vergleichen. Modell, iOS-Version, aktive Bildwiederholrate, Build, Stromsparmodus, Temperaturzustand und Cachezustand dokumentieren. Eine Messung auf einem 60-Hz-Gerät und eine weitere auf einem ProMotion-Gerät mit tatsächlich hoher Bildwiederholrate vorsehen. Der Leerlauf braucht keine 120 Bilder pro Sekunde.

## Was im Code isoliert ist

| Bereich | Erwartetes Verhalten |
|---|---|
| Abspielzeit | `StudioProgress` ist der einzige eigene Zeitgeber in den Studio-Ansichten. Im Mini beträgt sein Mindestintervall 250 ms, im Player 100 ms. Während einer Seek-Geste übernimmt die Fingerposition. Die Bewegung des Players läuft unabhängig davon. |
| Öffnen | Nur der Transformationsmodifikator beobachtet den Hub. Beim Öffnen nutzt der Player Cover aus dem Speicher. Die eigene Ladeaufgabe für die volle Auflösung, die native Ausgabewahl, die Abfrage des Freigabelinks und die Details starten nach dem Öffnen. Abbrechen einer Schließgeste erhält die Details. |
| Ränder | Ein kontrastreiches Cover beim ersten Scrollen hinter Titel und Avatar bewegen. Die volle Unschärfe soll bis unter den tiefsten Knopf reichen und dann weich auslaufen. Hinter der unteren Leiste sollen Farben leicht sichtbar bleiben. |
| Spulen | Ein Tipp auf die Leiste verändert die Position nicht. Den Griff ziehen, den Vorgang abbrechen und mit einem Titelwechsel wiederholen. Nur das Loslassen nach einem gültigen Ziehen darf die Position ändern. |
| Wischen | `StudioTranslation` beobachtet den horizontalen Versatz. Beim Richtungswechsel darf sich das benachbarte Cover ändern. Bei unveränderter Richtung genügt es, das bestehende Paar zu verschieben. |
| Sammlung und Radio | Die Covertransformation und die Deckkraft des Titels haben eigene Beobachter. Der Abspielknopf wechselt am gemessenen Übergabepunkt. Die Meldungen der Scrollposition für das Cover enden bei 250 pt. |
| Speicher | Pro Sitzung hält `StudioTints` höchstens 32 Farbproben ohne Bilddaten. Ein Wechsel der Quelle erhält einen eigenen Schlüssel. Die Bildspeicher und die Wiedergabe bleiben gemeinsam genutzt. |
| Suche und Bibliothek | Beim Zurückkehren werden beantwortete Abfragen derselben Datenrevision wiederverwendet. Sortieren läuft außerhalb des UI-Threads, abgebrochene Aufträge dürfen spätere Ergebnisse nicht überschreiben. |

## Gerätetest

Vor der Messung die folgenden Punkte am iPhone prüfen.

- In jeder der sechs klassischen Ansichten alle drei Hintergründe auswählen, dann ein eigenes Foto wählen, die App neu öffnen und das Foto ersetzen und entfernen. Beim Entfernen darf das Original in Fotos nicht verändert werden.
- Schwarze Seide, Schneefall, Polarlicht, Koi-Teich, Sommerwiese und Kirschblüte bei pausierter Musik beobachten. Im Vordergrund müssen sie sich bewegen, im Hintergrund müssen Wiedergabe und Animation der Hintergründe ruhen. Mit „Bewegung reduzieren“ das Standbild prüfen.
- Bei einem deutlichen Coverwechsel die Farbanpassung ein- und ausschalten. Bei deaktivierter Anpassung muss der Hintergrund seine Farben behalten. Die transparente und die deckende Oberfläche in allen Stilen vergleichen. Studio behält seinen dunklen Hintergrund.
- In Studio unter Einstellungen das Profil ändern, die Einstellungen für die Mediathek öffnen und zum vorherigen Design zurückkehren. Profil, Wiedergabe und Transparenz prüfen.
- Einen Titel spielen und auf dem Sperrbildschirm sowie im Kontrollzentrum das Medienfeld antippen. Prüfen, ob Sone mit demselben Titel, derselben Position und derselben Warteschlange zurückkehrt.

1. Nach Kaltstart einen lokalen Titel mit Cover starten. Den Player einmal per Tipp öffnen, per Geste schließen und zehnmal wiederholen. Ersten und weitere Durchgänge getrennt aufzeichnen. Die Ausgabe und das Teilen nach dem Öffnen prüfen. Bei halb heruntergezogenem Player loslassen und die Rückkehr zur vorherigen Position prüfen.
2. Im Mini und im Player mehrmals horizontal hin und her wischen. Nach einem Richtungswechsel abbrechen, dann einen Titelwechsel vollständig ausführen. Doppelte Einträge, Ende der Warteschlange und automatischen Wechsel während des Wischens einbeziehen.
3. Durch lange Playlists und die Bibliothek scrollen. Den Übergabepunkt zwischen großem und kompaktem Kopf mehrfach überqueren. Der Abspielknopf bleibt eindeutig bedienbar und das Bild flackert beim Wechsel zwischen Tabs nicht. Schnelles Tippen in die Suche, Filterwechsel und Zurücknavigieren müssen den letzten Stand liefern.
4. Mit dem SwiftUI-Instrument je 30 Sekunden normale Wiedergabe, Pause, geöffnetes Menü und Hintergrund beobachten. Regelmäßige Aktualisierungen durch die Abspielzeit gehören nur zum sichtbaren Fortschritt. Bei Pause, Verdeckung und inaktiver Szene muss dieser Zeitgeber ruhen. Den weiterlaufenden Audiostream getrennt von der Oberfläche beurteilen.
5. In Instruments Speicher vor und nach 50 Wechseln zwischen Studio und der gewohnten Oberfläche vergleichen. Nach Beruhigung dürfen frühere Instanzen von `StudioLift`, `StudioTints` und `StudioCatalog` nicht wachsen. Alle sechs bisherigen Designs einzeln auf erhaltene Einstellungen, Titel, Position und Reihenfolge prüfen.
6. Dieselben Szenen mit reduzierter Bewegung und im Stromsparmodus wiederholen. Auf VoiceOver-Bedienung sowie abgeschnittene Texte bei großer Schrift achten. Energie bei gleicher Helligkeit und derselben lokalen Aufnahme jeweils fünf Minuten unter denselben Bedingungen vergleichen.

## Messergebnis pro Szene

In Instruments die Dauer der Frames (P50, P95, P99 und Maximum), verpasste Fristen, Hänger über 100 ms und Zeit bis zur ersten sichtbaren Reaktion dokumentieren. Bei tatsächlich anliegenden 60 Hz stehen 16,67 ms pro Bild zur Verfügung, bei 120 Hz 8,33 ms. Für aufgewärmte Bewegungen sind mindestens 99 % fristgerechte Frames und keine Hänger über 100 ms das Ziel. Zusätzlich Speicheränderung und Energieindikator protokollieren. Die Abnahme auf Hardware steht aus.
