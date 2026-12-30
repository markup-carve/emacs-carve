# carve-mode

An Emacs major mode for [Carve](https://github.com/markup-carve/carve), a lightweight
markup language for documents and the web whose mnemonic is "the markup looks like its output."

`carve-mode` provides syntax highlighting, a `%%` comment syntax, an imenu
index of headings, outline support, and an optional preview command for `.crv`
files. It follows Carve 0.2; see [Carve 0.2](#carve-02) for what
changed from 0.1.

## Features

- Optional language-server support via
  [carve-lsp](https://github.com/markup-carve/carve-lsp): diagnostics, hover,
  completion, go-to-definition, workspace-wide rename, find-references, code
  actions and formatting. See below - it is opt-in and does nothing unless
  you ask for it.
- Headings with `=` through `======` or `#` through `######`, with imenu and
  `outline-minor-mode` support.
- The inline family: `/italic/`, `*bold*`, the brace forms `{*...*}`,
  `{/.../}`, `{_..._}`, `{~...~}`, `{=...=}`, and the brace-only superscript
  `{^super^}` and subscript `{,sub,}`. Underline, strike and highlight have
  only the brace form, so a bare `_`, `~`, `=`, `^` or `,` is literal text.
- Inline code `` `code` ``, raw inline `` `x`{=html} ``, the inline literal
  ``!`x` ``, and escaped characters `\*` (the pair is markup, and an escaped
  delimiter cannot open a run).
- Links `[text](url)`, titled links, autolinks `<url>` / `<email>`, reference
  links `[text][ref]`, collapsed `[ref][]`, link definitions `[ref]: url`,
  images `![alt](src)`, reference images `![alt][ref]` and `![alt][]`, spans
  `[text]{.c}`, and cross-references `</#id>`.
- Lists: `-` `*` bullets, `1.` / `1)` / `a.` ordered, task items
  `- [ ]` / `- [x]`, and definition lists (`:: term` / `:  def`).
- Blockquotes `>` and caption / attribution lines `^ ...`.
- Abbreviation definitions `*[TERM]: expansion`.
- Hard breaks (a trailing backslash), the one inline mark that renders to
  nothing and so the one most worth showing.
- Fenced code (` ``` `) with an optional language, quoted
  `"header"`, and `[label]`; raw fences ` ```=FORMAT `. A fence body is
  highlighted by its language's own major mode (see Customization).
- Comments: line comments `%%` and `%%%`-fenced block comments.
- Fenced divs and admonitions `:::` with type words and optional title/label,
  the line block, the local hard-break block, and the composite figure
  (`::: |`, `::: \` and `::: figure`).
- Block-attribute lines `{#id .class key=val}` and inline attribute blocks.
- Attribute blocks that end a code fence or div opener, as in
  ` ```js {.x} ` or `::: note {#n}`. A brace that is followed by other words
  is not an attribute block, and neither is a brace on a raw fence or a sigil
  div such as `::: >`.
- Tables: `|`, header `|=`, cell alignment in braces (`|={>}`, `|{~v .x}`),
  rowspan `^`, colspan `<`, and `+` continuation rows. A row may end in an
  attribute block or a `%%` comment. A pipe that is escaped or inside a code
  span is cell text, `|=` is a header mark only before a blank, a pipe or an
  alignment (`|=SUM(A1)|` is data), and `^` or `<` is a span marker only alone
  in a cell that has a cell to merge with: the one above in the same head, body
  or foot, or the one to its left.
- Footnotes: references `[^id]`, inline footnotes `^[text]`, and definitions
  `[^id]: ...`.
- Snippets: definitions `{$name}: value` at column 0 and uses `{{ $name }}`,
  with the name in `carve-snippet-face`.
- Math: inline `` $`...` ``, display `` $$`...` ``, and fenced ` ```math `.
- Frontmatter blocks (`---`, `--- toml`, `---json`, ...) at the document
  start. Without a closing `---` the block runs to the end of the buffer.
- Mentions `@name` and tags `#tag` (a name holds a letter, so `#123` is
  text) behind any character but a letter, a digit or a backslash, inline
  extensions `:name[content]`, and
  CriticMarkup `{+ins+}` `{-del-}` `{# comment #}`.
- The braced (forced) spellings `{*x*}` `{/x/}` `{_x_}` `{~x~}` `{=x=}`, each
  in the face of the mark it means, and the combined `/*bold italic*/`.
- Thematic breaks `***` (three or more stars).
- The typographic replacements: the dash runs `--` and `---`, the ellipsis,
  the arrows `<--` `-->` `<-->` `<==` `==>` `<=>`, the comparison operators
  `!=` `<=` `>=`, `(tm)` `+-`, and the braced en dash `{--}`. `->`, `(c)` and
  `(r)` stay text.
  These carry `carve-typographic-face`, which marks source the renderer
  replaces with a character you did not type. A hyphen run that opens a word
  after whitespace is a flag rather than a dash, so `git log --oneline` stays
  literal.

## Installation

### Manual

Put `carve-mode.el` on your `load-path` and require it:

```elisp
(add-to-list 'load-path "/path/to/emacs-carve")
(require 'carve-mode)
```

Files ending in `.crv` then open in `carve-mode` automatically.

### use-package

```elisp
(use-package carve-mode
  :load-path "/path/to/emacs-carve"
  :mode "\\.crv\\'")
```

When installed from a package archive, drop the `:load-path`.

## Optional CLI preview

If a `carve` command-line tool is on your `exec-path`, two commands render
Carve to its output format:

- `C-c C-c` (`carve-preview-buffer`) renders the whole buffer.
- `C-c C-r` (`carve-compile-region`) renders the active region.

The rendered document goes to `*Carve Output*`, and what the CLI reports, such
as an include that is not found, to `*Carve Diagnostics*`. When the CLI fails,
the command stops with an error, and shows `*Carve Diagnostics*` if there is no
output. In a buffer that visits a file, an include such as `{{ part.crv }}` is read from the
directory of that file (`--include-root`).

The mode loads and works fully without the CLI; the preview commands simply
report that the tool is missing. Set `carve-command` to point at a specific
binary if it is not named `carve`.

## Importing Markdown, HTML, Djot or BBCode

`M-x carve-import-file` converts a file to Carve with `carve import --from` and
writes the result next to it with a `.crv` extension (`notes.md` becomes
`notes.crv`), then visits the new file.

- It defaults to the current buffer's file when its extension is known
  (`.md`, `.markdown`, `.html`, `.htm`, `.djot`, `.bbcode` and a few more, see
  `carve-import-formats`); otherwise it asks for a file.
- With a prefix argument (`C-u M-x carve-import-file`) it also asks for the
  source format.
- If the `.crv` file already exists, or is open with unsaved changes, it asks
  before overwriting it.
- When the CLI fails or prints nothing, no file is written and its output
  goes to the `*Carve Import*` buffer. The result is always written as UTF-8.

It runs the same `carve-command` as the preview commands. The command is
autoloaded, so it works from a Markdown buffer before `carve-mode` has loaded.

## Customization

`M-x customize-group RET carve RET` exposes `carve-command`,
`carve-import-formats` and the faces
(`carve-heading-face`, `carve-bold-face`, `carve-italic-face`, and the rest),
which inherit sensible defaults from the standard font-lock faces.

Fence bodies are fontified natively: the body is highlighted in a scratch
buffer with the major mode its info string names, and those faces are layered
over `carve-code-face`. A ` ```carve ` body gets Carve's own highlighting.
CSV and TSV fences highlight separators, quoted fields, and doubled quotes
without requiring an installed CSV mode.

- Set `carve-fontify-code-blocks-natively` (default `t`) to nil to leave
  every body in the single code face.
- `carve-code-lang-modes` maps a language word to a mode, with aliases such as
  `js`, `sh`/`bash`, `py`, `rb`, `el` and `carve`/`crv`. A word not listed
  tries `LANG-mode`. When no such mode is installed, the body keeps the code
  face. Entries in `major-mode-remap-alist` apply, so remapping `js-mode` to
  `js-ts-mode` there covers fences too.

## Language server (optional)

`carve-mode` is font-lock: per-line regular expressions with no container
state. That is a reading aid, and the limitations section below names the two
places it costs something. Those are not fixable with a better regexp - they
need a real parse of the document, which is what
[carve-lsp](https://github.com/markup-carve/carve-lsp) has.

What it adds is the class of question no font-lock rule can answer: which
`[^note]` has no definition, which `</#id>` cross-reference points at nothing,
and that `**bold**` is a Markdown habit that renders in Carve as two literal
asterisks around bold text. Plus workspace-wide rename, go-to-definition,
find-references, completion, code actions and formatting.

```sh
npm i -g @markup-carve/carve-lsp
```

```elisp
(require 'carve-lsp)
(carve-lsp-setup)
```

Nothing starts on its own. Loading `carve-lsp.el` registers no hook and starts
no process - attaching a server spawns one, and that is your decision rather
than a side effect of installing a major mode. If the server is not on
`exec-path`, `carve-lsp-setup` is a no-op that RETURNS a reason instead of
signalling, so an init file that calls it stays loadable on a machine that has
never installed it.

Both clients are supported, because Emacs has two and neither is the obvious
default across versions:

| Client | When |
| --- | --- |
| eglot | built in from Emacs 29, a package before that |
| lsp-mode | when eglot is absent and lsp-mode is installed |

`carve-lsp-setup` returns which one it registered with (`eglot` or `lsp-mode`),
or `nil` and a reason.

The workspace root is found by walking up for `.git`. That matters rather than
being a detail: rename and find-references are workspace-wide, so renaming a
heading id updates every cross-reference that points at it - and a server rooted
at the file's own directory would silently narrow that to one folder.

Options:

```elisp
(setq carve-lsp-command '("carve-lsp" "--stdio")) ; the server command
(setq carve-lsp-settings nil)                     ; sent as the `carve' section, set before setup
(setq carve-lsp-autostart t)                      ; nil registers without hooking
```

Setting `carve-lsp-autostart` to `nil` registers the server with the client but
leaves starting it to you - registration alone is enough if you want it
available rather than automatic.

### Lint rules

Carve 0.2.3 turns eight style rules off by default:
`block-opener-overindented`, `fence-closer-indented`,
`figure-group-single-panel`, `heading-marker-mixed`,
`list-item-block-overindented`, `plus-attach`, `slash-emphasis-across-lines`
and `table-column-arity`. A carve-lsp built on Carve 0.2.3 reports them only
when the `severities` setting names them. Any severity except `"off"` turns a
rule on, and `"off"` turns off any rule:

```elisp
(setq carve-lsp-settings
      '((severities . ((heading-marker-mixed . "warning")
                       (plus-attach . "information")
                       (bare-html-tag . "off")))))
(carve-lsp-setup)
```

The server receives this as
`{"carve":{"severities":{"heading-marker-mixed":"warning","plus-attach":"information","bare-html-tag":"off"}}}`.
The carve-lsp guide lists every rule and the other settings.

With eglot 1.9 or newer, `carve-lsp-setup` also adds these settings as the
`carve` section of the default `eglot-workspace-configuration`, next to any
sections you set there before the call. A project that sets
`eglot-workspace-configuration` in its `.dir-locals.el` replaces that default,
so give it a `:carve` section of its own.

## Export

Export comes from carve-lsp, not from `carve-mode`: without the language server
there is nothing to export with. carve-lsp has three source actions for a `.crv`
buffer:

| Action | Writes |
| --- | --- |
| **Export as Markdown** | `notes.md` next to `notes.crv` |
| **Export as HTML** | `notes.html` next to `notes.crv` |
| **Export as PDF** | `notes.pdf` next to `notes.crv` |

Carve-lsp 0.2 writes Markdown through the Carve 0.2 writer registry.

Pick one with `M-x eglot-code-actions` (eglot) or `M-x lsp-execute-code-action`
(lsp-mode). The Markdown and HTML actions are offered only to a client that can
create files from a workspace edit. lsp-mode can; the eglot that ships with
Emacs 29 and 30 cannot, so there the menu shows neither. If a text export leaves
the target as an unsaved buffer, save it to write the file.

**Export as PDF** works with both clients, but the server offers it only when
`carve-lsp-settings` turns it on:

```elisp
(setq carve-lsp-settings '((pdfExportCommand . t)))
(carve-lsp-setup)
```

The server runs this export and writes the file itself. It uses
`crv2pdf` from [carve-pdf](https://github.com/markup-carve/carve-pdf) when that
is on `PATH` (clone it and run `make install`), which gives the better page
layout. Otherwise it prints the rendered HTML with an installed Chrome,
Chromium or Edge in headless mode. Neither tool comes with carve-lsp. To point
at a specific executable, add the `pdf` keys to the same setting before calling
`carve-lsp-setup`:

```elisp
(setq carve-lsp-settings
      '((pdfExportCommand . t)
        (pdf . ((crv2pdfPath . "/path/to/crv2pdf")
                (browserPath . "/path/to/chromium")))))
(carve-lsp-setup)
```

They reach the server as `carve.pdf.crv2pdfPath` and `carve.pdf.browserPath`
in its initialization options. Set only the key you need: a configured
`crv2pdfPath` is always used, and `browserPath` applies only when no `crv2pdf`
is found. A failed export shows the tool's error output.

## Carve 0.2

`carve-mode` reads Carve 0.2. The spec's `spec/0.2/UPGRADING.md` lists every
source change; these are the ones the highlighting shows:

- `=` headings sit beside `#` headings.
- Only a fence, a `:::` container, a `%%%` comment fence, a table row and a
  `***` break end a paragraph. A heading, quote, attribute line, definition or
  term directly under text is part of the text, and a `%%` comment line does
  not end the paragraph.
- `---`, `___` and spaced runs such as `* * *` are no thematic breaks, and a
  `~~~` run opens no fence.
- A bare `_x_`, `~x~` or `=x=` is text; write `{_x_}`, `{~x~}` or `{=x=}`.
  `{~old~>new~}` is a strike of `old~>new`, not a substitution.
- A `+` bullet and a grid table border are text, and so is a lone `+` line,
  except at column 0 directly below a list item or a quote: there it attaches
  the block on the next line. The `+` table continuation row stays.
- A GFM separator row is an ordinary table row, and a glued `|=>` or `|=~` is
  cell text; alignment goes in braces (`|={>}`).
- A caption sits directly below its block, with no blank line between.
- `carve-import-file` runs `carve import --from FORMAT FILE`; 0.1's
  `carve migrate` is gone.

The preview and import commands need a Carve 0.2 `carve` CLI:

```sh
npm i -g @markup-carve/carve@^0.2
```

The language server for 0.2 is carve-lsp 0.2
(`npm i -g @markup-carve/carve-lsp@^0.2`).

## Known limitations

Carve's bare-delimiter emphasis obeys context-sensitive word-boundary rules
(see `docs/examples.md` in the Carve repo) that a regexp-based font-lock cannot
fully reproduce. `carve-mode` approximates them by requiring an opener to sit
at the start of a line or after whitespace or an opening bracket, so a handful
of edge cases (intraword literals, unmatched openers spanning lines) may be
highlighted slightly more or less eagerly than the renderer would parse them.
A closer needs a non-space before it and no letter or digit after it, and a
run may cross one line break into a line that continues the paragraph.
The fontification is a reading aid, not a parser.

Block context is read from the lines above, the way the engine reads it: a
heading, quote, list marker, attribute line, definition, term or `^ ` line
after paragraph or item text is text, and a caption is painted only directly
below a table row, a fence, a quote, an image or display math line or a
container fence. Inside `> ` quotes,
headings, list markers, definitions, tables and container fences are painted.
`M-q` fills a paragraph, a list item, a quote (behind its markers) or a
definition, and leaves headings, table rows and their `+` continuation rows,
fences, container fences, a `+` that attaches a block, attribute lines, and code
or comment block bodies alone. Every line in a line block (`::: |`) or a
hard-break block (`::: \`) stays as it is, and so does a line with a `%%`
comment, wherever the `%%` stands, in code as well. A line that ends in a hard
break is not joined with the next one. Blanks inside inline code, a link
destination or title, or a glued attribute block are neither squeezed nor used
to wrap, so such a line can run past `fill-column`. A line is not wrapped where
a part of it alone would mean something else, such as `***` or a leading
`{.class}`. `fill-region`, `M-q` on a
selection and Auto Fill mode follow the same rules; a selection is filled in
whole lines. Filling reads lines one at a time, so it also
stops at a heading-, quote- or attribute-shaped line that Carve 0.2 reads as a
lazy line of the paragraph above, and a quote-shaped line of that kind stays as
it is.

A link label or destination stays on its line and is read up to 500
characters; a longer one is not painted as a link.

A bare delimiter never pairs across an inline link, an image or an autolink
(PART 9 §9 E2a), so `/see [x](http://a.b/c/) now/` is one italic run. That
holds at any parenthesis depth in the destination. A run around any other
painted construct, such as a code span, is still not highlighted.

Block openers accept a leading indent, because a block opens at its container's
content column and that column is zero only at the top level. A per-line rule
cannot tell a container's indent from a stray one, so an indented opener at the
TOP level, where the language says the line is literal text, is painted as an
opener anyway. That is the same trade the thematic-break rule has always made,
and it is an over-approximation rather than missing highlighting. A fence's
CLOSER is exact, though: it has to sit at its opener's own column, because a
delimiter-shaped line indented past the opener is content. That is what lets a
document about Carve hold a Carve fence as sample text.

An UNTERMINATED fence is the one place that trade is not made, because there it
would cost the whole buffer rather than one line. A fence opener with no closer
is a block only at column zero, and there its body runs to the end of the
document - which is what the engine reads, and what the mode now paints.
Indented, the engine reads the same three lines as an inline code span with no
block anywhere, so the mode leaves it alone: painting it would let one stray
indented delimiter turn the rest of the file into code.

Inline runs that hold a payload are bounded by their PARAGRAPH rather than by
their line, which is where the engine bounds them: a code span, `{% ... %}` and
`{# ... #}` may be written across a soft line break. A blank line ends all
three, and so does the end of a table row. A backtick run with no partner is
text, and the markup and comments after it stay live. A code span that is
continued on a `+` row is the exception: the mode does not follow it there.

The constructs that are deliberately not fontified are listed with their
reasons in `carve-mode.el`, under "Constructs this mode does not fontify, and
why". Two of them carry no marker at all (a blank line, a soft break), one is
the absence of a marker (a paragraph), and one is a judgement on the record as
issue 23 (the smart quote, which would put a face on every apostrophe).

Every rule here is a per-line regexp with no container state, which shows up in
two places around composite figures (`::: figure`, PART 9 §4c). A bare
`::: figure` nested inside an open figure group is a generic container in the
language, but `carve-mode` fontifies it as a group. And the `^ ` caption line
below a closing fence is a caption only after a `::: figure` closer; the mode
fontifies it after any `:::` closer. Both are over-approximations rather than
missing highlighting, and both need a real container model to fix - which is
what the language server above has, so enabling it is the answer to this
section rather than a better regexp.

Comments are the one place the mode does keep block state. `%%` gets its
comment syntax from the syntax table, which knows nothing about what a `%%`
run sits inside, so a `syntax-propertize-function` walks the buffer and takes
the comment flags back off a `%` that cannot open a comment where it stands -
inside a fenced body, inside a backtick run, inside an autolink, inside a
link, and where the run is not preceded by whitespace. Two consequences worth
knowing. The pass rescans the whole buffer on every change, because whether a
line sits inside a fence is a fact about every line above it. And inside a
label the mode is deliberately over-eager: the engine hides `[x %% y](u)`
down to `x` while still rendering the link, and the mode paints the whole
label as link text - keeping the link, which is the part a reader needs.
