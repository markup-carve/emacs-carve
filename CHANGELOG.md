# Changelog

All notable changes to carve-mode are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Releases before 0.1.5 are described on the
[releases page](https://github.com/markup-carve/emacs-carve/releases).

## [Unreleased]

## [0.2.3] - 2026-12-30

- `carve-lsp-settings` still apply after Eglot connects. Eglot sent an empty workspace configuration that cleared them; they are now part of its default for Carve buffers, and a `carve` section you set yourself wins (#115).
- Preview and import use the `carve-command` of the current buffer, and the preview resolves includes next to the file. What the CLI reports goes to `*Carve Diagnostics*` instead of the HTML (#116).
- A failed preview signals a `user-error`, so a keyboard macro or a calling command stops (#119).
- `M-q` keeps hard breaks, comment lines, table rows, line blocks, headings and the blanks inside code and links (#117). `fill-region`, `M-q` on a selection and Auto Fill follow the same rules (#123).
- Imenu, Outline and the highlighting agree on what a heading is, also in paragraphs of more than 200 lines, and promoting or demoting a heading in Outline changes its marker (#118).
- An unmatched backtick is text, so the markup and comments after it are highlighted. Table rows with escaped pipes, pipes in code, attributes or trailing comments are read as rows, and long tables with inline code no longer slow the highlighting down (#120).
- Quote markers, task boxes with any state, letter and roman list markers, attribute blocks behind an element, the URL and title of a reference definition, div titles, autolinks with any scheme and blocks directly behind a list marker are highlighted. An ordered marker below item text and an indented link definition are text. Lists of thousands of items are colored about ten times faster (#124).
- A `^` or `<` in a table is colored only when it merges with a cell, and the text of a line block opens no block. A definition is colored only outside every container, and nothing in an attribute block without an element is colored. Blocks behind a description or footnote marker are highlighted, and so are mentions and tags behind any sign (#126).
- The guide shows how to turn on **Export as PDF**, which carve-lsp offers only with the `pdfExportCommand` setting (#126).
- Preview and import are tested against the Carve 0.2.4 CLI (#127).

**Full Changelog**: https://github.com/markup-carve/emacs-carve/compare/0.2.2...0.2.3

## [0.2.2] - 2026-12-19

- Font lock colors the attribute blocks that end a code fence or div opener, as in ` ```js {.x} ` and `::: note {#n}` (Carve 0.2.3). A brace followed by other words, a brace on a raw fence and one on a sigil div stay uncolored (#103).
- Inline attribute blocks follow the Carve 0.2 grammar. A colon hosts a block only as the end of a `:name:` symbol, so `:::{.x}` is text again; language tags have no length limit; every part of a block is checked; and an attribute line may hold a glued run of blocks (#105).
- Code fences inside block quotes are read as fences: the attribute run after the opener is colored, the body is code behind its quote markers, and the fence ends at its closer or where the quote ends. A line with a backtick after the opening run is inline code, not a fence, at any depth (#109).
- The guide shows how to turn lint rules on and off through `carve-lsp-settings`, including the eight style rules that Carve 0.2.3 turns off by default (#107).
- A lazy line in a block quote stays inside an open inline code span, so a `::: note {.y}` there is code, not a div. A div ends a span only when it opens at a real container prefix (#113).
- Code and comment fences follow the container that holds them: a fence in a list item needs its lines indented past the marker, a fence in a block quote ends at the first line without the quote marker, and a comment fence inside a block quote is recognized (#114).

**Full Changelog**: https://github.com/markup-carve/emacs-carve/compare/0.2.1...0.2.2

## [0.2.1] - 2026-12-12

- Font lock colors the twelve complete arrow runs and exact comparison signs. Rejected one-character and overlong shafts, plus compound comparisons, stay text (#101).

**Full Changelog**: https://github.com/markup-carve/emacs-carve/compare/0.2.0...0.2.1

## [0.2.0] - 2026-12-04
Highlighting, preview and import follow Carve 0.2.

### Breaking

- `carve-import-file` runs `carve import --from FORMAT FILE`, the Carve 0.2 command; the 0.1 `carve migrate` is gone, so import needs a 0.2 CLI (#81, #82).
- Bare `_x_`, `~x~` and `=x=`, the `{~old~>new~}` substitution, the lone `+` continuation line, `+` bullets, `---` and `___` breaks, spaced breaks, `~~~` fences and the glued `|=>` alignment are no longer highlighted: Carve 0.2 reads them as text (#81).

### Fixes

- `std::vec[0]` and names that end in `-` or `_` are no longer highlighted as inline extensions (#92).
- A heading directly below the front matter is highlighted, and a code fence in a metadata body no longer colors the text after it (#93).

### Improvements

- `=` headings are highlighted and indexed in imenu and outline, beside `#` headings (#81).
- A heading, quote, attribute line, definition or term directly under paragraph or item text is shown as text, and a `%%` comment line no longer ends a paragraph, as Carve 0.2 reads them (#81).
- A caption is highlighted only directly below its block (#81).
- A `{$name}: value` snippet definition and a `{{ $name }}` snippet use are highlighted, with the new `carve-snippet-face` for the name (#90).
- Leaf extension lines (`::youtube[ID]{width=640}`) and glued div names (`:::note`) are highlighted (#92).
- Typed metadata blocks (`---yaml`, `---toml`, `---json`) are highlighted after line 1 (#93).

## [0.1.11] - 2026-11-12

Highlighting follows the Carve 0.1.14 spec readings, and carve-lsp settings reach the server.

### Fixes

- `carve-lsp-settings` reaches carve-lsp from eglot and lsp-mode: both clients send it under the `carve` key the server reads (#79).
- A trailing dot after a mention or tag name is sentence punctuation, not part of the name (#75).

### Improvements

- Highlighting follows the Carve 0.1.14 readings: braced cell alignment (`|={>}`), frontmatter that runs to the end of the buffer when it has no closer, spaced thematic breaks, `->`, `<-`, `(c)` and `(r)` as text, mention and tag names that need an ASCII letter, and two spaces after a letter or roman dot marker (#76).
- The guide documents the carve-lsp export actions, including Export as PDF, and the `carve.pdf.crv2pdfPath` and `carve.pdf.browserPath` options (#79).

**Full Changelog**: https://github.com/markup-carve/emacs-carve/compare/0.1.10...0.1.11

## [0.1.10] - 2026-10-24

The Emacs package now carries the attribution header required for MELPA submission.

### Improvements

- Package files include the AI assistance attribution required by MELPA (#71).

**Full Changelog**: https://github.com/markup-carve/emacs-carve/compare/0.1.9...0.1.10

## [0.1.9] - 2026-10-23

### Fixed

- On Emacs 27 and 28, fontifying a block-attribute line no longer fails with
  `void-function string-empty-p`; `subr-x` is now loaded (#70).

### Changed

- Faces that set their own weight, slant or underline now inherit `bold`,
  `italic` or `link` instead, so a theme or customization of the parent face
  carries through (#70).
## [0.1.8] - 2026-10-23

### Added

- `csv` and `tsv` fence bodies are highlighted: every field takes a value face
  and the separator the operator face (#64, #65, #66).

### Fixed

- A lone `+` is painted as a continuation marker only at column 0 of its
  container or right after a block opener, where the engine reads one (#67).
- A quote opened on a list item line takes its first-block `+` where the
  engine does (markup-carve/carve#3421): `- > +` is a marker when the next
  line starts a non-list block at column 0, at the line's indent or at the
  quote's column, and `-  > +` is text (#69).
- Every quote marker in a line's opener run is painted: the second `>` of
  `> > q` and the `>` of `- > q` (#69).
- The inline attribute face goes only to an attribute block the engine
  attaches, glued to an element closer; `{.x}` elsewhere in prose is text
  (#63).

## [0.1.7] - 2026-10-15

### Fixed

- `M-q` no longer joins block lines: every block opener starts a paragraph,
  single-line blocks (headings, table rows, fences, container fences, comment
  and attribute lines, thematic breaks) separate, code and comment block
  bodies are left alone, a quote is filled behind its markers and a list item
  wraps under its text (#59).
- A list marker or `^ ` line after a paragraph line is text, and a caption is
  painted only below a block that takes one. A marker after a list item's
  lazy continuation still opens the next item (#59).
- Headings, list markers, definitions, tables and container fences are
  painted inside `> ` quotes (#59).
- A link or image label may wrap inside its paragraph but no longer reaches
  past it, a citation label stays on its line, and a line of unclosed
  brackets is no longer quadratic (#59, #60).
- A `%%` at the start of a label or after a space inside one hides the rest
  of the label only, so the link still forms and the text after it stays
  live; `::: note [%% hidden]` hides its label (#59).
- A tab before `%%` no longer opens a comment, except as indentation (#59).
- An escaped backtick, bracket, `<` or `$` no longer opens a code span, a
  link, an autolink or inline math (#59).
- `|` is table punctuation only on a row that opens and closes with a pipe (#59).
- An emphasis run encloses the runs inside it (`/it *b* it/`), may cross one
  line break, and needs a flanking closer (`*a*b` is text) (#59).
- imenu and outline skip headings inside code and comment blocks, and
  outline no longer matches seven or more `#` (#59).
- Editing a large buffer no longer re-propertizes and re-scans it from the
  top on every keystroke: fence state is cached up to the first change (#59).

## [0.1.6] - 2026-10-14

### Fixed

- A `^ text` line before the first block remains prose, including after
  leading blank lines (#57).
- Both package headers declare the release they ship in. 0.1.5 reported
  itself as 0.1.4 to package managers (#56).

## [0.1.5] - 2026-10-08

### Added

- `M-x carve-import-file` converts a Markdown, HTML, Djot or BBCode file to a
  sibling `.crv` and visits it. It takes the format from the extension, asks
  before overwriting, and reports CLI errors in `*Carve Import*` (#42).
- Fence bodies are fontified by their language's own major mode, the way
  `markdown-fontify-code-blocks-natively` does it. Plain body text still reads
  as code and the inline Carve rules stay out.
  `carve-fontify-code-blocks-natively` turns that off, and
  `carve-code-lang-modes` maps language words to modes (#44).

### Fixed

- A block quote reads at document contrast, with a stronger border and its
  attribution aligned to the body it credits (#50).

- The bundled `sample.crv` matches its cross-reference against the id's own
  case. `</#plan>` was written as though it reached a heading `{#Plan}`; names
  compare case exactly from carve 0.1.8, so it did not (#47).
