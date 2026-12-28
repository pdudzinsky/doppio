# Doppio: instrukcja awaryjna · [English](RECOVERY.md)

## Mac nie zasypia albo Doppio nie odpowiada?
<!-- symbol: lifepreserver -->

Aby od razu przywrócić uśpienie, skopiuj to polecenie i uruchom je w Terminalu:

```
sudo pmset -a disablesleep 0
```

1. Otwórz Terminal (Aplikacje › Narzędzia).
2. Otwórz nowe okno (⌘N), wklej polecenie (⌘V) i naciśnij Return.
3. Jeśli Terminal zapyta o hasło (Password:), wpisz hasło do Maca i naciśnij Return. Podczas pisania hasło się nie wyświetla.

Doppio tego nie cofnie: zauważy zmianę i wróci do trybu normalnego.

Sprawdź, czy się udało. To polecenie pokaże 0, gdy Mac znów może zasnąć, albo 1, gdy uśpienie jest nadal wyłączone:

```
pmset -g | grep SleepDisabled
```

## Menu pokazuje błąd pomocnika
<!-- symbol: exclamationmark.triangle -->

Gdy menu Doppio pokazuje „Pomocnik Doppio nie działa”, „Pomocnik Doppio nie odpowiada”, „Pomocnik Doppio ma inną wersję”, „Pomocnik Doppio odpowiada błędnie” albo „Tryb bez uśpienia jest niedostępny”, zainstaluj Doppio ponownie. Uruchom to polecenie w folderze z kodem źródłowym Doppio (po instalacji według README to doppio w folderze domowym); zapyta o hasło:

```
make install
```

Instalacja uruchamia pomocnika na nowo, w wersji zgodnej z aplikacją. Jeśli nie masz już tego folderu, pobierz kod źródłowy ponownie: [github.com/pdudzinsky/doppio](https://github.com/pdudzinsky/doppio).

## Pomocnik nie może zapisać stanu
<!-- symbol: internaldrive -->

Gdy menu pokazuje „Pomocnik Doppio nie może zapisać stanu”:

1. Sprawdź, czy na dysku jest wolne miejsce.
2. Jeśli komunikat nie zniknie w ciągu minuty, zainstaluj Doppio ponownie. Uruchom to polecenie w folderze z kodem źródłowym Doppio:

   ```
   make install
   ```

   Instalacja tworzy folder stanu pomocnika (`/Library/Application Support/Doppio`), jeśli go brakuje, i przywraca mu właściciela i uprawnienia.

## Zatrzymaj, wyłącz albo usuń Doppio
<!-- symbol: power -->

### Zatrzymaj Doppio

Pomocnik (przy zatrzymaniu sam przywraca uśpienie):

```
sudo launchctl bootout system/com.doppio.helper
```

Jeśli pomocnik nie odpowiadał, może nie przywrócić uśpienia. Wtedy uruchom też polecenie awaryjne z początku instrukcji.

Aplikacja: wybierz „Zakończ Doppio” w menu Doppio albo, gdy menu się nie otwiera, uruchom:

```
launchctl bootout gui/$(id -u)/com.doppio.app
```

Jeśli filiżanka nadal jest na pasku menu, zakończ Doppio w Monitorze aktywności.

### Wyłącz pomocnika na stałe

Wyłącz go bez usuwania:

```
sudo launchctl disable system/com.doppio.helper
```

Potem zatrzymaj pomocnika jak wyżej. Samo wyłączenie nie zatrzymuje działającego pomocnika.

Aby znów go włączyć, zainstaluj Doppio ponownie (instalacja sama cofa wyłączenie). Uruchom to polecenie w folderze z kodem źródłowym Doppio:

```
make install
```

Albo uruchom te dwa polecenia, w tej kolejności:

```
sudo launchctl enable system/com.doppio.helper
```

```
sudo launchctl bootstrap system /Library/LaunchDaemons/com.doppio.helper.plist
```

### Usuń wszystko

Jeśli folderu z kodem źródłowym Doppio już nie ma, najpierw pobierz go ponownie: [github.com/pdudzinsky/doppio](https://github.com/pdudzinsky/doppio). W tym folderze uruchom jedno z tych poleceń:

```
make uninstall
```

```
sudo ./scripts/uninstall.sh
```

Jeśli masz skonfigurowany Claude Code, jego skill i ustawienia dla Doppio zostają. Jak je usunąć, opisuje README: [Odinstalowanie](https://github.com/pdudzinsky/doppio/blob/main/README.pl.md#odinstalowanie).

## Sprawdź stan i przejrzyj logi
<!-- symbol: doc.text.magnifyingglass -->

Stan uśpienia: 1 oznacza wyłączone uśpienie; 0 albo brak wiersza – włączone.

```
pmset -g | grep SleepDisabled
```

Logi Doppio z ostatniej doby:

```
log show --last 1d --predicate 'subsystem == "com.doppio"'
```
