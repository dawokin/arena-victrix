# Credits — сторонние ассеты Arena Victrix

Игра целиком построена на процедурной геометрии и процедурном звуке: меши,
материалы и эффекты собираются кодом (`MeshKit`, `CharacterRigBuilder`,
`WeaponMeshBuilder`, `ColosseumBuilder`), музыка — из `godot/assets/audio`.
Единственные внешние вещи, кроме шрифта Inter (OFL), — паки, перечисленные
ниже. Их условия использования смотрите на странице автора: файлы паков в
репозиторий кладутся как есть, а игра их только читает.

| Пак | Автор | Ссылка | Что берём |
|---|---|---|---|
| **Roman Gladiator 3D Asset Pack** | Obilis | <https://obilis.itch.io/roman-gladiator-3d-asset-pack> | трёхмерные модели гладиаторов: тела, броня, шлемы, оружие |
| **Roman Gladiator 3D Sample Pack** | ShortSolutions | <https://shortsolutions.itch.io/roman-gladiator-3d-sample-pack> | образцы моделей для сверки масштаба и посадки оружия в кисти |
| **Free Ancient Rome / Roman Empire Game Icon Pack (46 Icons, Grayscale)** | sownddddd | <https://sownddddd.itch.io/free-ancient-rome-roman-empire-game-icon-pack-46-icons-grayscale> | 46 серых иконок: оружие, щиты, шлемы, удары, защита, монеты, лавры, символы интерфейса |

## Где это видно в игре

* В лобби, в панели **НАСТРОЙКИ**, есть компактная кнопка **АВТОРЫ**: она
  открывает то же окно, что и этот файл, только короче — название пака, автор,
  ссылка (кнопка **ОТКРЫТЬ** отправляет её в браузер) и одна строка о том, что
  из пака взято.
* Таблица авторов живёт в одном месте — `godot/scripts/data/Credits.gd`. Её
  читают окно в лобби, этот файл и контент-аудит (`--audit` и клавиша **F9**):
  он проверяет, что у каждой строки есть автор, ссылка `https://` и описание.

## Шрифт

**Inter** — SIL Open Font License 1.1, `godot/assets/fonts/`
(<https://rsms.me/inter/>).

## Если добавляете новый пак

1. Положите файлы в `godot/assets/…` отдельной папкой с именем пака.
2. Добавьте строку в `godot/scripts/data/Credits.gd` (`id`, `title`, `author`,
   `url`, `source`, `note`) — окно и аудит подхватят её сами.
3. Допишите строку в таблицу выше.
4. Прогоните `godot --headless --path godot -- --audit` — он проверит ссылку и
   поля.
