# AGENTS.md – PHP-Flavor-Release

Diese Anleitung gilt für Releases von `kickstart-flavor-php`.
Ein Release besteht aus einem versionierten Branch, einem veröffentlichten
Multi-Arch-Image, einem README-Eintrag und einem eigenen Rebuild-Workflow.

## 1. Release vorbereiten

- Zielversion `X.Y` festlegen (Beispiel: `8.5`).
- Den aktuellen Stand von `master`, bestehende Branches `release/*`,
  `README.md` und `.github/workflows/` prüfen.
- Einen bereits vorhandenen Release-Branch nicht neu anlegen, überschreiben
  oder per Force-Push verschieben.
- Release-relevante Codeänderungen zunächst reviewbar vorbereiten. Der
  Ausgangscommit muss zur gewünschten PHP-Version passen.
- Vor dem Publish die Freigabe und den Versions-Scope klären.

## 2. Flavor konfigurieren

| Pfad | Prüfung bzw. Änderung |
|---|---|
| `Dockerfile` | Ubuntu-Basis und feste CKit-Version wählen; keine unversionierte CKit-Referenz. |
| `kickstart/flavor/build.d/50-install-apache-php.sh` | PHP- und Apache-Pakete, PHP-Extensions, Composer sowie weitere Tools auf der gewählten Distribution prüfen. |
| `kickstart/conf/etc/php/X.Y/mods-available/` | PHP-Konfiguration, insbesondere `kickstart.ini` und `xdebug.ini`, auf die tatsächliche PHP-Version ausrichten. Alte Versionspfade und veraltete Direktiven prüfen. |
| `kickstart/conf/etc/apache2/` | Apache-Konfiguration, PHP-Integration, DocumentRoot und FallbackResource prüfen. |
| `kickstart/run/prepare.d/` | Environment-Defaults und Startkonfiguration prüfen; keine neuen Defaults direkt im Dockerfile verdrahten. |
| `test/.kick.yml`, `test/www/index.php` | Vorhandenen HTTP-Smoke-Test für das lokale Test-Image berücksichtigen. |

Die Distributionsversion allein garantiert nicht die PHP-Version. Die
tatsächlich installierte PHP-Version und benötigten Extensions müssen geprüft
werden. Keine bestehenden Release-Branches oder deren Images unbeauftragt
verändern. Keine Composer-Security-Checks deaktivieren, um einen Build zu
erzwingen.

## 3. Release-Branch und initialer Publish

1. `release/X.Y` vom bestätigten, getesteten Ausgangscommit erstellen.
   Bei PHP 8.5 war dies `master` mit Ubuntu 26.04 und CKit 1.9.0.
2. `.github/workflows/build_on_push_or_tag.yml` muss den neuen Branch
   erfassen. Der Push bzw. die Branch-Erstellung löst `build_on_push_or_tag`
   aus; aus `release/X.Y` wird das Image
   `ghcr.io/nfra-project/kickstart-flavor-php:X.Y`.
3. GitHub Actions bis zum erfolgreichen Build & Push prüfen. Der Workflow
   baut für `linux/amd64` und `linux/arm64`. Das Ergebnis darf nicht mit einem
   eventuell noch laufenden Build von `master` (`unstable`) verwechselt werden.
4. Nur bei erfolgreichem Publish das versionierte Image in Consumer-Projekten
   verwenden. Falls ein Run nicht startet oder fehlschlägt, Ursache beheben,
   den passenden Run erneut starten und Ergebnis dokumentieren.

## 4. README und regelmäßige Rebuilds

Auf einem Arbeitsbranch mit PR gegen `master`:

- In `README.md` unter `## Tags` eine Zeile für `X.Y` ergänzen: tatsächliche
  Ubuntu-Version, `release/X.Y`, konkrete CKit-Version und Link auf
  `https://github.com/nfra-project/kickstart-flavor-php/tree/release/X.Y`.
- `.github/workflows/schedule_X.Y.yml` anlegen. Den neuesten passenden
  Release-Workflow als Vorlage verwenden (z. B. `schedule_8.5.yml`).
- Automatische Rebuilds analog zu den vorhandenen Releases konfigurieren.
  Abweichende Frequenzen nur bei bestätigtem Bedarf.

| Workflow-Feld | Vorgabe |
|---|---|
| `name` | `schedule-X.Y` |
| `on.schedule` | `11 10 * * 1,3` (Montag und Mittwoch, 10:11 UTC) |
| `on.workflow_dispatch` | Manuelle Ausführung ermöglichen. |
| Checkout `ref` | `release/X.Y`, niemals `master` oder `unstable`. |
| Registry | `ghcr.io`, Authentifizierung über `${{ secrets.GITHUB_TOKEN }}`. |
| `jobs.<job>.permissions` | `packages: write`, nur erforderliche Berechtigungen. |
| Image-Tag | `ghcr.io/nfra-project/kickstart-flavor-php:X.Y`. |
| `platforms` | `linux/amd64,linux/arm64`. |
| `push` | `true` für den Release-Workflow. |

Kein `pull_request` oder `pull_request_target` für Publish-Workflows. Der
Schedule muss auf dem Default-Branch `master` vorhanden sein; er wird erst
nach dem Merge des PR aktiv. Vor dem Merge keine Aktivierung behaupten.
Nach dem Merge Workflow-Registrierung prüfen und bei Bedarf den manuellen
Run auslösen; anschließend den Build- und Publish-Status kontrollieren.

## 5. Build und Runtime validieren

Bei lokal verfügbarer Docker-Umgebung, vom Release-Checkout aus:

```bash
docker build --pull -t test/image -f Dockerfile .
docker run --rm --entrypoint php test/image -v
docker run --rm --entrypoint php test/image -m
cd test
./../.kicker/kickstart.static.sh --offline :test
cd ..
```

Nach erfolgreichem Publish das Registry-Image prüfen (Beispiel PHP 8.5):

```bash
IMAGE=ghcr.io/nfra-project/kickstart-flavor-php:8.5
docker buildx imagetools inspect "$IMAGE"
docker run --rm --entrypoint php "$IMAGE" -v
docker run --rm --entrypoint php "$IMAGE" -r \
  'exit(PHP_MAJOR_VERSION === 8 && PHP_MINOR_VERSION === 5 ? 0 : 1);'
```

Für andere Versionen Image-Tag und PHP-Assertion anpassen. Falls keine
lokale Docker-Umgebung verfügbar ist, die gleichen Prüfungen per CI ausführen.
Erfolg der Multi-Arch-Publikation, PHP-Major/Minor-Version, erforderliche
Extensions und HTTP-Smoke-Test separat dokumentieren. Eine nicht ausgeführte
Prüfung ausdrücklich als offen melden.

## 6. Consumer-Migration und Abschluss

Bei beauftragten Consumer-Upgrades erst nach erfolgreichem Image-Publish:

- `Dockerfile` und `.kick.yml` auf dasselbe versionierte Image umstellen.
- PHP-Paketnamen und Extensions an die Zielversion anpassen; Composer-
  Kompatibilität prüfen.
- Build und PHP-Version im Consumer prüfen. Ein PR-Build darf ohne
  ausdrückliche Freigabe weder Images veröffentlichen noch deployen.

Release-Abnahme:

- [ ] `release/X.Y` vorhanden und korrekter Commit verifiziert.
- [ ] Initialer Build und GHCR-Publish für beide Architekturen erfolgreich.
- [ ] PHP-Version und benötigte Extensions geprüft.
- [ ] HTTP-Smoke-Test durchgeführt oder als offen dokumentiert.
- [ ] `README.md` enthält die korrekten Release-Daten.
- [ ] `schedule_X.Y.yml` auf `master` vorhanden und Workflow aktiv.
- [ ] Beauftragte Consumer auf das Release migriert und Builds geprüft.
- [ ] PRs, Build-URLs, tatsächlich geprüfte Versionen und offene Punkte
  im Abschlussbericht benannt.

Ein offener PR ist kein Merge; ein laufender Build ist kein veröffentlichter
Release. Keine fremden Änderungen überschreiben und keine PRs ohne
ausdrückliche Freigabe mergen.
