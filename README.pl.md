<div align="center">

<img src="docs/images/icon.png" width="128" alt="Ikona Doppio: szklana filiżanka kawy na tle nocnego nieba">

# Doppio

*Podwójne. Z wieczkiem. Na wynos.*

**Nie pozwala MacBookowi zasnąć: przy zamkniętej klapie, na baterii i bez zewnętrznego monitora.**

[![CI](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml/badge.svg)](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml)
[![Wersja 0.1.0](https://img.shields.io/badge/wersja-0.1.0-blue)](CHANGELOG.md)
[![macOS 26 lub nowszy](https://img.shields.io/badge/macOS-26%2B-blue)](#wymagania)
[![Licencja: MIT](https://img.shields.io/badge/licencja-MIT-green)](LICENSE)

[English](README.md) · Polski

<img src="docs/images/pl/demo.gif" width="860" alt="Animacja, 30 sekund. Zamknięcie klapy usypia MacBooka, a razem z nim Claude Code. Gdy włączysz Doppio na pasku menu, Claude pracuje dalej przy zamkniętej klapie, a Ty prowadzisz sesję z telefonu. Potem Claude dostaje długie zadanie z dopiskiem „Jak już wszystko skończysz, uśpij Maca”, kończy je i sam usypia Maca.">

</div>

Wpisz w Claude Code `/remote-control`, uruchom długie zadanie, włącz na pasku menu tryb bez uśpienia, zamknij klapę i odejdź od biurka. MacBook pracuje dalej, a Ty śledzisz sesję z telefonu przez [Remote Control](https://code.claude.com/docs/en/remote-control).

## Po co powstało Doppio

Doppio to podwójne espresso, tym razem dla Twojego MacBooka.

Claude Code potrafi godzinami pracować bez Twojego udziału, a dzięki Remote Control prowadzisz sesję z telefonu. Sesja działa jednak na MacBooku: gdy zamkniesz klapę, Mac zasypia, praca staje w pół drogi, a z telefonu go nie obudzisz.

Doppio powstało z myślą o agentach, którzy pracują, gdy nie ma Cię przy komputerze. Samo powstrzymanie Maca przed uśpieniem to dopiero połowa. Nikt go wtedy nie pilnuje, więc tryb bez uśpienia musi kończyć się sam, gdy coś pójdzie nie tak, a do uśpienia Maca musi wystarczyć wiadomość do agenta.

Sam macOS ma kilka sposobów na to, żeby Mac nie zasnął, ale każdemu czegoś brakuje:

| Sposób | Czego brakuje |
| --- | --- |
| `caffeinate` w Terminalu | Na baterii Mac po zamknięciu klapy i tak zasypia. |
| Zewnętrzny monitor | Mac nie śpi z zamkniętą klapą, ale tylko przy biurku i z reguły z podłączonym zasilaczem. |
| `sudo pmset -a disablesleep 1` | Działa przy zamkniętej klapie, ale trzeba pamiętać, żeby to potem wyłączyć. Dopóki nikt tego nie zrobi, macOS nie uśpi Maca nawet przy krytycznym poziomie baterii albo przegrzaniu. |

Doppio zmienia to samo ustawienie systemu co polecenie `pmset` z tabeli i dodaje to, czego w nim brakuje. Tryb bez uśpienia włączasz na pasku menu, a kończy się sam: o ustawionej godzinie, zanim rozładuje się bateria, gdy Mac za bardzo się nagrzeje, po restarcie i wtedy, gdy aplikacja przestanie działać. Pilnuje tego mały pomocnik, jedyna część Doppio, która działa jako root ([Jak to działa](#jak-to-działa)).

Inne aplikacje też nie pozwalają Macowi zasnąć przy zamkniętej klapie, na przykład [Amphetamine](https://apps.apple.com/us/app/amphetamine/id937984704?mt=12) albo projekty open source: [Double Shot](https://github.com/noahelhadedy/double-shot) i [Sleepless](https://github.com/Aboudjem/Sleepless). Doppio stawia na rozmowę z agentem: mówisz Claude Code, także z telefonu, kiedy Mac może zasnąć, a Claude Code go usypia.

## Do czego się przydaje

- **Długie zadanie dla agenta przed wyjściem.** Zlecasz je Claude Code, zamykasz klapę i wychodzisz. Dopisz „jak skończysz, uśpij laptopa”, a po powrocie zastaniesz skończoną pracę i uśpionego Maca ([jak to skonfigurować](#uśpij-macbooka-z-telefonu)).
- **Kolejne zadania z telefonu.** Sesja trwa, gdy Cię nie ma: odpowiadasz na pytania agenta i mówisz mu, co ma zrobić dalej.
- **Inne długie zadania.** Długa kompilacja, pobieranie dużych plików albo kopia zapasowa: MacBook dokończy je z zamkniętą klapą. Do najdłuższych podłącz zasilacz: na baterii tryb bez uśpienia kończy się poniżej 20 %.
- **Praca do wybranej godziny.** Włączasz tryb bez uśpienia na 1, 2 lub 4 godziny albo do 23:30. Potem Mac znów zasypia jak zwykle, nawet jeśli zapomnisz wyłączyć ten tryb.

## Wymagania

- MacBook z układem scalonym Apple (Apple silicon)
- macOS 26 lub nowszy
- aktualne Command Line Tools (krok 1 poniżej); Xcode nie jest potrzebny
- konto administratora, bo instalator używa `sudo`; Doppio działa potem tylko na koncie, z którego je zainstalowano
- do prowadzenia sesji z telefonu: Claude Code zalogowany przez claude.ai (klucz API nie wystarczy) i [Remote Control](https://code.claude.com/docs/en/remote-control); w planach Team i Enterprise musi je najpierw włączyć właściciel organizacji (Owner)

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

3. Opcjonalnie: najpierw wypróbuj wersję demo. Na pasku menu pojawi się filiżanka: kliknij ją, a zobaczysz prawdziwe menu z wierszem „Tryb demonstracyjny”. Ta wersja niczego nie instaluje i nie zmienia uśpienia. Zamkniesz ją z jej własnego menu.

   ```bash
   make run-mock
   ```

4. Zainstaluj Doppio. Część aplikacji działa jako root, więc przed wpisaniem hasła przejrzyj [scripts/install.sh](scripts/install.sh). Podczas pisania hasło się nie wyświetla.

   ```bash
   make install
   ```

   macOS może poinformować, że Doppio dodało elementy działające w tle: to pomocnik i sama aplikacja, która otwiera się po zalogowaniu. Instalacja zamyka też wersję demo, jeśli jeszcze działa.

5. Kliknij filiżankę na pasku menu i wybierz „Włącz tryb bez uśpienia”: filiżanka napełni się kawą. Jeśli jej nie widać (gdy na pasku brakuje miejsca, ikony się chowają, także za wcięciem ekranu), otwórz Doppio ze Spotlight; menu pojawi się wtedy przy wskaźniku. Zanim zamkniesz klapę, zostaw MacBooka tam, gdzie ma przepływ powietrza, [nie w torbie](#zanim-zamkniesz-klapę).

6. Jeśli używasz Claude Code, pozwól mu usypiać MacBooka na Twoją prośbę, także z telefonu, tak jak w animacji na górze. [Co to zmienia](#skonfiguruj-claude-code).

   ```bash
   make claude-code
   ```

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

Instalacja wyłącza tryb bez uśpienia; po niej włącz go ponownie. Jeśli masz [skonfigurowany Claude Code](#skonfiguruj-claude-code), uruchom też ponownie `make claude-code`: skill i jego reguły mogły się zmienić.

### Odinstalowanie

```bash
cd ~/doppio
make uninstall
```

To polecenie usuwa wszystko z tabeli i ustawienia Doppio, a jeśli Doppio wyłączyło uśpienie, przywraca je. Folder z kodem źródłowym zostaje; możesz go potem usunąć. Jeśli już go nie ma, najpierw sklonuj go ponownie. Jeśli masz [skonfigurowany Claude Code](#skonfiguruj-claude-code), usuń też `~/.claude/skills/doppio` i wiersze Doppio z `~/.claude/settings.json`.

## Jak używać

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pl/status-dark.png">
  <img src="docs/images/pl/status-light.png" width="376" align="middle" alt="Góra menu Doppio: bez uśpienia do 18:50, zostały 3 godz. 42 min, bateria 64 %">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pl/time-limit-dark.png">
  <img src="docs/images/pl/time-limit-light.png" width="376" align="middle" alt="Okno limitu: tarcza 24-godzinna ustawiona na jutro, 07:30">
</picture>

</div>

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

Zamknięty MacBook, który nie śpi, nagrzewa się. Zostaw go tam, gdzie ma przepływ powietrza, a nie w torbie ani pod kocem. Przy wyłączonym uśpieniu macOS sam nie uśpi Maca, gdy ten się przegrzewa albo poziom baterii jest krytyczny. Doppio pilnuje obu tych rzeczy i w razie potrzeby kończy tryb bez uśpienia.

Zamknięcie klapy wyłącza też wyświetlacz. To, czy i po jakim czasie Mac się wtedy zablokuje, zależy od ustawienia „Wymagaj hasła, gdy wygaszacz jest aktywny lub wyświetlacz był wyłączony” (Ustawienia systemowe > Ekran blokady).

## Uśpij MacBooka z telefonu

Najpierw [skonfiguruj Claude Code](#skonfiguruj-claude-code), raz, póki jesteś przy Macu, i wpisz `/remote-control` w sesji, którą chcesz prowadzić z telefonu. Na telefonie znajdziesz ją w aplikacji Claude, w zakładce Code, albo na [claude.ai/code](https://claude.ai/code). Potem wystarczy napisać do Claude Code „możesz już uśpić laptopa” albo z góry: „jak skończysz, uśpij laptopa” lub „uśpij laptopa o 23:30”. W odpowiedzi zobaczysz, kiedy tryb bez uśpienia się skończy: za dwie minuty, chyba że podasz inną porę. MacBook z zamkniętą klapą wtedy zasypia. Do tego czasu możesz jeszcze napisać „jednak nie”.

- Żeby obudzić Maca, otwórz klapę; z telefonu się nie da. Do tego czasu stoją wszystkie sesje Claude Code na tym Macu.
- Przy otwartej klapie Mac nie zaśnie o tej godzinie, tylko gdy zamkniesz klapę albo gdy będzie bezczynny. To drugie potrafią zablokować inne aplikacje, w tym aplikacja Claude.

Claude Code korzysta z trzech poleceń, które działają też w Terminalu i w skryptach. Żadne z nich nie włącza trybu bez uśpienia.

| Polecenie | Co robi |
| --- | --- |
| `/Applications/Doppio.app/Contents/MacOS/Doppio sleep` | kończy tryb bez uśpienia za dwie minuty, chyba że i tak skończy się wcześniej |
| `/Applications/Doppio.app/Contents/MacOS/Doppio sleep 23:30` | kończy go o podanej godzinie, dziś albo jutro, nawet jeśli limit miał go zakończyć wcześniej |
| `/Applications/Doppio.app/Contents/MacOS/Doppio cancel` | cofa `sleep`, także kilka z rzędu: tryb bez uśpienia odzyskuje limit sprzed nich, chyba że skończyłby się przez to wcześniej |
| `/Applications/Doppio.app/Contents/MacOS/Doppio status` | mówi, czy tryb bez uśpienia jest włączony i do kiedy |

Każde wypisuje jeden wiersz, po angielsku. Kod wyjścia 0 oznacza, że polecenie zrobiło swoje.

### Skonfiguruj Claude Code

Najpierw [zaktualizuj](#aktualizacja) Doppio, chyba że jest świeżo zainstalowane. Potem uruchom to polecenie; jeśli kod źródłowy jest gdzie indziej niż w `~/doppio`, zmień pierwszy wiersz:

```bash
cd ~/doppio
make claude-code
```

Polecenie zmienia dwie rzeczy w `~/.claude`, czyli w folderze Claude Code, a pozostałe ustawienia i pliki zostawia bez zmian:

1. Dodaje [skill](integrations/claude-code/doppio/SKILL.md), z którego Claude Code wie, kiedy użyć poleceń Doppio.

2. Dopisuje do `settings.json` poniższe wpisy. Dzięki trzem regułom Claude Code uruchomi polecenia bez pytania, gdy nie ma Cię przy Macu. Ostatni wpis ma znaczenie tylko wtedy, gdy używasz piaskownicy (sandbox) Claude Code, która inaczej odcinałaby polecenia od pomocnika.

   ```json
   {
     "permissions": {
       "allow": [
         "Bash(/Applications/Doppio.app/Contents/MacOS/Doppio sleep *)",
         "Bash(/Applications/Doppio.app/Contents/MacOS/Doppio cancel)",
         "Bash(/Applications/Doppio.app/Contents/MacOS/Doppio status)"
       ]
     },
     "sandbox": {
       "excludedCommands": [
         "/Applications/Doppio.app/Contents/MacOS/Doppio *"
       ]
     }
   }
   ```

Jeśli otwarta wcześniej sesja nie zna skilla, wpisz w niej `/reload-skills`.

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
- Aplikacja i jej polecenia rozmawiają z pomocnikiem przez XPC. Pomocnik przyjmuje połączenia tylko od użytkownika, który go zainstalował. Ograniczenia tego sprawdzenia opisuje [SECURITY.md](SECURITY.md) (po angielsku).

## Język

Doppio mówi po angielsku i po polsku. Język bierze z macOS: ten z dwóch, który stoi wyżej na liście Preferowane języki (Ustawienia systemowe > Ogólne > Język i region), a gdy nie ma tam żadnego z nich, angielski. Żeby wybrać język tylko dla Doppio, dodaj je tam w sekcji Aplikacje albo wpisz to polecenie (dla angielskiego `en` zamiast `pl`):

```bash
defaults write com.doppio.app AppleLanguages -array pl
```

Cofnięcie: `defaults delete com.doppio.app AppleLanguages`. Po każdej z tych zmian zakończ Doppio i uruchom je ponownie (zakończenie wyłącza tryb bez uśpienia). Polecenia, `make install`, `make claude-code` i `make uninstall` zawsze piszą po angielsku.

## Rozwój projektu

| Polecenie | Co robi |
| --- | --- |
| `make test` | uruchamia testy; żaden nie zmienia ustawień zasilania |
| `make run-mock` | otwiera wersję demo (wiersz „Tryb demonstracyjny” w menu), bez pomocnika |
| `make snapshots` | rysuje nagłówek menu, ikony i okna do `build/snapshots`, z opisem struktury menu (`menus.txt`) |
| `make readme-images` | rysuje na nowo nieruchome obrazy z tego README na podstawie zrzutów |
| `make icon` | rysuje na nowo ikonę `Resources/AppIcon.icns` na podstawie `scripts/icon.swift` |
| `make help` | pokazuje wszystkie cele |

Układ kodu i wymagania dla pull requestów opisuje [CONTRIBUTING.md](CONTRIBUTING.md), a listę zmian [CHANGELOG.md](CHANGELOG.md) (oba po angielsku). Błędy i pomysły zgłaszaj jako [issues](https://github.com/pdudzinsky/doppio/issues), a problemy z bezpieczeństwem tak, jak opisuje [SECURITY.md](SECURITY.md).

## Licencja

MIT, zobacz [LICENSE](LICENSE).

Doppio to niezależny projekt: nie jest powiązany z firmą Anthropic ani przez nią zatwierdzony.
