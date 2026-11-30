# Sudoku

A calm sudoku for iPhone, iPad and the browser, made with Godot 4.5. Free, no ads, no
accounts, nothing sent anywhere: progress lives on the device.

- **1200 levels**, 300 in each of four difficulties. Any level can be opened at any time;
  "next up" walks through them in order, and "Random game" gives a fresh puzzle (a level
  in disguise: digits renamed, rows, columns and bands shuffled, so it is as hard as
  promised).
- **Difficulty is the technique a puzzle needs**, not how many digits are given. Easy:
  last free cell and only place. Medium: adds only digit. Hard: needs pointing cells or
  line and box. Expert: needs pairs, a triple or an X-Wing. Every puzzle has one solution
  and can be solved by reasoning, without guessing.
- **Notes**: a pencil mode for small candidate digits in a cell. A right digit removes
  itself from the notes in its row, column and box.
- **Hints that teach**: first where to look, then why (the technique, with the cells and
  digits it rests on marked on the board), and only then the digit. If a digit on the
  board is wrong, the hint says so first.
- **Lessons** ("How to play"): the rules and each technique on a real position, ending
  with the player making the move. A new player gets the first three before level 1.
- Digits go in either way: pick a cell and tap a digit, or pick a digit and tap cells.
  Undo, eraser, a count of how many of each digit are left.
- Mistakes are shown but cost nothing by default; settings offer "three and the level
  starts over" and "don't check". Two looks, pastel "marmalade" and plain black and white, each light and dark (follows the system), English and
  Russian, sounds and vibration, time and statistics kept quietly.
- On a computer: digits, arrows, Backspace, N (notes), H (hint), Z (undo).

## Layout

| | |
|---|---|
| `scripts/sudoku.gd` | solver by technique, brute-force solver, generator, grader, hint finder |
| `scripts/game.gd` | one game: digits, notes, undo, saving |
| `scripts/board.gd` | draws the grid and its animations |
| `scripts/game_screen.gd` | the game screen |
| `scripts/menus.gd` | home, levels, random game, lessons, statistics, settings |
| `scripts/lesson.gd`, `scripts/hints.gd` | lessons and hint pages |
| `scripts/t.gd` | every text, English and Russian |
| `scripts/ui.gd` | colours (light and dark), fonts, button styles |
| `scripts/selftest.gd` | the checks CI runs |
| `assets/levels/` | the level packs and the lesson positions |

## Running

Open the folder in Godot 4.5 and press Play, or:

```bash
godot --path .
```

The self-test (every level has exactly one solution and needs the techniques its
difficulty promises; hints solve whole puzzles in both languages; saving and undo; every
screen builds):

```bash
godot --headless --path . -- --selftest
```

A screenshot of a screen with made-up progress (see `scripts/shots.gd` for the names):

```bash
godot --path . --resolution 600x1300 -- --shot=game_hint --out=shot.png --lang=ru --dark
```

## Levels

`assets/levels/*.txt` hold one puzzle per line, easiest first. They are generated, with
fixed seeds, by:

```bash
GODOT=godot tools/levels/build.sh 300
```

```bash
godot --headless --path . -s tools/levels/examples.gd > assets/levels/examples.txt
```

The second command picks the positions the lessons use. Regenerating changes the levels,
so saved progress would point at different puzzles: do it before a release, not after.

## Builds

CI (`.github/workflows/build.yml`) runs the self-test and exports the web build on every
push. The version is `<series>.<run number>`, the series being `config/version` in
`project.godot`; a release has its own number.

**TestFlight.** Actions > build > Run workflow. With "Release version" `0.2.0` it also
makes the tag `v0.2.0` and a GitHub release; left empty it uploads the branch as
`<series>.<run number>`. Pushing a tag `v0.2.0` does the same as a release run. It needs
the repository secrets `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`
(`tools/ios/set-secrets.sh` stores them) and an app with the bundle id `xyz.iante.sudoku`
in App Store Connect.

**On your own iPhone or iPad from a Mac**: `tools/ios/build.sh`.

**Web.** With the secrets `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`
(`deploy/cloudflare/setup-secrets.sh`) every push to `main` publishes the web build to
Cloudflare Workers as `sudoku-game`; without them the job is skipped. A custom domain
goes in `deploy/cloudflare/wrangler.jsonc`.

## Credits

Font: Nunito (SIL Open Font License, `assets/fonts/OFL.txt`). Sounds are synthesised in
`scripts/sfx.gd`.
