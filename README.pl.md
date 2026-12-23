<div align="center">

<img src="docs/images/icon.png" width="128" alt="Ikona Doppio: szklana filiżanka kawy na tle nocnego nieba">

# Doppio

**Nie pozwala MacBookowi zasnąć: przy zamkniętej klapie, na baterii i bez zewnętrznego monitora.**

[![CI](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml/badge.svg)](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml)
[![Wersja 0.1.0](https://img.shields.io/badge/wersja-0.1.0-blue)](CHANGELOG.md)
[![macOS 26 lub nowszy](https://img.shields.io/badge/macOS-26%2B-blue)](#wymagania)
[![Licencja: MIT](https://img.shields.io/badge/licencja-MIT-green)](LICENSE)

[English](README.md) · Polski

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pl/status-dark.png">
  <img src="docs/images/pl/status-light.png" width="376" align="middle" alt="Góra menu Doppio: bez uśpienia do 18:50, zostały 3 godz. 42 min, bateria 64 %">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pl/time-limit-dark.png">
  <img src="docs/images/pl/time-limit-light.png" width="376" align="middle" alt="Okno limitu: tarcza 24-godzinna ustawiona na jutro, 07:30">
</picture>

</div>

Uruchom długie zadanie w Claude Code, włącz na pasku menu tryb bez uśpienia, zamknij klapę i odejdź od biurka. MacBook pracuje dalej, a Ty śledzisz sesję z telefonu przez [Remote Control](https://code.claude.com/docs/en/remote-control). Tak samo zadziała kompilacja, pobieranie albo kopia zapasowa.

Samo `caffeinate` tu nie wystarczy: bez zewnętrznego monitora zamknięcie klapy i tak usypia MacBooka. Doppio wyłącza uśpienie w całym systemie za pośrednictwem małego pomocnika, jedynej części, która działa jako root ([Jak to działa](#jak-to-działa)).

Tryb bez uśpienia działa bez limitu albo do ustawionej godziny. Kończy się też sam, zanim rozładuje się bateria albo Mac się przegrzeje.

Na razie Doppio robi tę jedną rzecz. Polecenie „Uśpij MacBooka” z telefonu to następny etap.

## Wymagania

- MacBook z układem scalonym Apple (Apple silicon)
- macOS 26 lub nowszy
- aktualne Command Line Tools (krok 1 poniżej); Xcode nie jest potrzebny
- konto administratora, bo instalator używa `sudo`; Doppio działa potem tylko na koncie, z którego je zainstalowano

## Instalacja

Gotowej paczki do pobrania jeszcze nie ma, bo Doppio nie jest podpisane certyfikatem Apple Developer ID. Aplikację budujesz ze źródeł na swoim Macu; samo budowanie trwa minutę albo dwie. Każde polecenie poniżej wklej do Terminala (Aplikacje > Narzędzia) i naciśnij Return.

1. Zainstaluj Command Line Tools, jeśli jeszcze ich nie masz:

   ```bash
   xcode-select --install
   ```

   Otworzy się okno: kliknij „Instaluj” i poczekaj do końca, zanim przejdziesz dalej. Jeśli Terminal odpowie, że narzędzia są już zainstalowane, sprawdź tylko, czy nie czeka na nie uaktualnienie (Ustawienia systemowe > Ogólne > Uaktualnienia).

   Jeśli Terminal pokaże „Możliwy złośliwy kod, wklejenie zablokowane”, to tak macOS ostrzega osoby, które rzadko używają Terminala. Sprawdź polecenie i wybierz „Wklej mimo to”.

2. Pobierz kod źródłowy:

   ```bash
   git clone https://github.com/pdudzinsky/doppio.git
   cd doppio
   ```

3. Opcjonalnie: najpierw wypróbuj wersję demo. Pokazuje prawdziwe menu z wierszem „Tryb demonstracyjny”, ale niczego nie instaluje i nie zmienia uśpienia. Zamkniesz ją z jej własnego menu.

   ```bash
   make run-mock
   ```

4. Zainstaluj Doppio. Część aplikacji działa jako root, więc przed wpisaniem hasła przejrzyj [scripts/install.sh](scripts/install.sh). Podczas pisania hasło się nie wyświetla.

   ```bash
   make install
   ```

   macOS może poinformować, że Doppio dodało elementy działające w tle: to pomocnik i sama aplikacja, która otwiera się po zalogowaniu. Instalacja zamyka też wersję demo, jeśli jeszcze działa.

5. Kliknij filiżankę na pasku menu i wybierz „Włącz tryb bez uśpienia”: filiżanka napełni się kawą. Jeśli jej nie widać (gdy na pasku brakuje miejsca, ikony się chowają, także za wcięciem ekranu), otwórz Doppio ze Spotlight; menu pojawi się wtedy przy wskaźniku.

### Co się instaluje

| Ścieżka | Co to jest |
| --- | --- |
| `/Applications/Doppio.app` | aplikacja na pasek menu |
| `/Library/PrivilegedHelperTools/com.doppio.helper` | pomocnik, działa jako root |
| `/Library/LaunchDaemons/com.doppio.helper.plist` | uruchamia pomocnika razem z Makiem |
| `/Library/Application Support/Doppio/` | konfiguracja i stan pomocnika |
| `~/Library/LaunchAgents/com.doppio.app.plist` | otwiera aplikację po zalogowaniu |

### Aktualizacja

Jeśli kod źródłowy jest gdzie indziej niż w `~/doppio`, zmień pierwszy wiersz:

```bash
cd ~/doppio
git pull
make install
```

Jeśli masz wydanie pobrane jako plik zip, `git pull` tam nie zadziała: pobierz [najnowsze wydanie](https://github.com/pdudzinsky/doppio/releases/latest) i uruchom `make install` w jego folderze.

Instalacja wyłącza tryb bez uśpienia; po niej włącz go ponownie.

### Odinstalowanie

```bash
cd ~/doppio
make uninstall
```

To polecenie usuwa wszystko z tabeli i ustawienia Doppio, a jeśli Doppio wyłączyło uśpienie, przywraca je. Folder z kodem źródłowym zostaje; możesz go potem usunąć. Jeśli już go nie ma, najpierw sklonuj go ponownie.

## Jak używać

Kliknięcie filiżanki, także prawym przyciskiem albo z klawiszem Control, otwiera to samo menu. Otwiera je też ponowne uruchomienie Doppio z Findera albo Spotlight.

- **Filiżanka**: pusta to tryb normalny, z kawą i parą to „Bez uśpienia”. Kropka w rogu oznacza nieprzeczytany komunikat, „!” sprawę do załatwienia, a przygaszona filiżanka łączenie z pomocnikiem.
- **Góra menu** pokazuje stan: tryb i godzinę końca („Bez uśpienia do 18:50”, „Zostały 3 godz. 42 min”), czy Mac zaśnie po zamknięciu klapy, baterię i to, co blokuje włączenie albo co zakończyło tryb i kiedy.
- **Polecenia**: „Włącz tryb bez uśpienia”, „Włącz z limitem ›” (1, 2 lub 4 godziny z godziną końca albo „Do wybranej godziny…”), a przy włączonym trybie „Wyłącz tryb bez uśpienia” i „Zmień limit ›” (te same opcje, „Bez limitu”, a przy ustawionym limicie także „Przedłuż o godzinę”).
- **Gdy trzeba**: „Przywróć uśpienie”, „Kopiuj polecenie awaryjne” i „Usuń komunikat”.
- **Zawsze**: „Instrukcja awaryjna” (RECOVERY.pl.md w oknie) i „Zakończ Doppio” (⌘Q). Zakończenie wyłącza tryb bez uśpienia.

### Kiedy tryb kończy się sam

- minie limit;
- przy zasilaniu z baterii jej poziom spadnie poniżej 20 % albo zostanie mniej niż 30 min pracy (włączenie wymaga wtedy co najmniej 25 %);
- macOS zgłosi krytyczny poziom baterii;
- bateria osiągnie 45 °C albo Mac będzie za gorący;
- aplikacja zniknie na dłużej niż 120 s;
- system się zrestartuje albo pomocnik ulegnie awarii;
- inny program albo polecenie awaryjne (niżej) przywróci uśpienie.

Jeśli klapa jest zamknięta, Mac wtedy zasypia. Menu pokazuje, dlaczego tryb się zakończył, a jeśli aplikacja wtedy działała, także o której. Ikona dostaje kropkę do czasu otwarcia menu. Koniec limitu to wyjątek: zostaje tylko cichy wiersz „Limit minął o …”, bez kropki.

### Zanim zamkniesz klapę

Zamknięty MacBook, który nie śpi, nagrzewa się. Zostaw go tam, gdzie ma przepływ powietrza, a nie w torbie ani pod kocem. Przy wyłączonym uśpieniu macOS sam nie uśpi Maca, gdy ten się przegrzewa albo poziom baterii jest krytyczny. Doppio pilnuje obu tych rzeczy i zamiast tego kończy tryb.

Zamknięcie klapy wyłącza też wyświetlacz. To, czy i po jakim czasie Mac się wtedy zablokuje, zależy od ustawienia „Wymagaj hasła, gdy wygaszacz jest aktywny lub wyświetlacz był wyłączony” (Ustawienia systemowe > Ekran blokady).

## Awaryjnie

Polecenie `sudo pmset -a disablesleep 0` zawsze przywraca uśpienie. Resztę opisuje [RECOVERY.pl.md](RECOVERY.pl.md); w menu to „Instrukcja awaryjna”, z przyciskiem, który kopiuje polecenie.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pl/recovery-guide-dark.png">
  <img src="docs/images/pl/recovery-guide-light.png" width="600" alt="Okno „Instrukcja awaryjna”: polecenie przywracające uśpienie z przyciskiem „Kopiuj”, kolejne kroki, a niżej inne sytuacje">
</picture>
</div>

## Jak to działa

Doppio korzysta z ogólnosystemowego ustawienia `SleepDisabled` (`pmset -a disablesleep`), które może zmienić tylko root.

- **Doppio.app** to aplikacja na pasek menu. Działa na Twoim koncie i sama nie zmienia ustawień zasilania.
- **doppiod** to mały pomocnik działający jako root (LaunchDaemon). Tylko on zmienia `SleepDisabled`. Pilnuje też limitu oraz progów baterii i temperatury, a po awarii, restarcie albo odinstalowaniu przywraca uśpienie.
- Aplikacja i pomocnik rozmawiają przez XPC. Pomocnik przyjmuje połączenia tylko od użytkownika, który go zainstalował. Ograniczenia tego sprawdzenia opisuje [SECURITY.md](SECURITY.md) (po angielsku).

## Język

Doppio mówi po angielsku i po polsku. Język bierze z macOS: ten z dwóch, który stoi wyżej na liście Preferowane języki (Ustawienia systemowe > Ogólne > Język i region), a gdy nie ma tam żadnego z nich, angielski. Żeby wybrać język tylko dla Doppio, dodaj je tam w sekcji Aplikacje albo wpisz to polecenie (dla angielskiego `en` zamiast `pl`):

```bash
defaults write com.doppio.app AppleLanguages -array pl
```

Cofnięcie: `defaults delete com.doppio.app AppleLanguages`. Po każdej z tych zmian zakończ Doppio i uruchom je ponownie (zakończenie wyłącza tryb bez uśpienia). `make install` i `make uninstall` zawsze piszą po angielsku.

## Rozwój projektu

| Polecenie | Co robi |
| --- | --- |
| `make test` | uruchamia testy; żaden nie zmienia ustawień zasilania |
| `make run-mock` | otwiera wersję demo (wiersz „Tryb demonstracyjny” w menu), bez pomocnika |
| `make snapshots` | rysuje nagłówek menu, ikony i okna do `build/snapshots`, z opisem struktury menu (`menus.txt`) |
| `make readme-images` | rysuje na nowo obrazy z tego README na podstawie zrzutów |
| `make icon` | rysuje na nowo ikonę `Resources/AppIcon.icns` na podstawie `scripts/icon.swift` |
| `make help` | pokazuje wszystkie cele |

Układ kodu i wymagania dla pull requestów opisuje [CONTRIBUTING.md](CONTRIBUTING.md), a listę zmian [CHANGELOG.md](CHANGELOG.md) (oba po angielsku). Błędy i pomysły zgłaszaj jako [issues](https://github.com/pdudzinsky/doppio/issues), a problemy z bezpieczeństwem tak, jak opisuje [SECURITY.md](SECURITY.md).

## Licencja

MIT, zobacz [LICENSE](LICENSE).

Doppio to niezależny projekt: nie jest powiązany z firmą Anthropic ani przez nią zatwierdzony.
