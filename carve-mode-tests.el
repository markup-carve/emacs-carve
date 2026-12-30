;;; carve-mode-tests.el --- Tests for carve-mode -*- lexical-binding: t; -*-

;; Author: markup-carve <https://github.com/markup-carve>
;; Assisted-by: Claude Code:claude-opus-5-5

;; SPDX-License-Identifier: MIT

;;; Commentary:

;; ERT tests for `carve-mode'.  Each test opens a snippet of Carve text in a
;; temporary buffer, forces font-lock, and asserts that representative
;; positions carry the expected face.  Run with:
;;
;;   `emacs -Q --batch -l ert -l carve-mode.el -l carve-mode-tests.el \
;;     -f ert-run-tests-batch-and-exit'

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'carve-mode)

(defun carve-test--face-at (text search)
  "Open TEXT in a `carve-mode' buffer, fontify, and return the face.
Point is moved to the start of the first match of SEARCH (a string),
and the `face' text property at that position is returned."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward search)
    (goto-char (match-beginning 0))
    (get-text-property (point) 'face)))

(defun carve-test--face-includes (face expected)
  "Return non-nil when FACE is EXPECTED or a list holding EXPECTED."
  (or (eq face expected)
      (and (listp face) (memq expected face))))

(defun carve-test--face-at-in-region (text search from)
  "Open TEXT, fontify ONLY from the first match of FROM to the end, return a face.
The `face\=' property at the first match of SEARCH is returned.

WHY NOT `font-lock-ensure\='.  That fontifies the WHOLE buffer, so the region a
matcher is handed is the buffer and a matcher that reads past its region can
never be caught reading past it.  Every multi-line construct here therefore has
one test that fontifies a LATER region of a buffer whose construct opened
earlier - the shape font-lock actually produces while editing, and the shape
that fails when `font-lock-extend-region-functions\=' does not widen far
enough."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-mode 1)
    (font-lock-flush)
    (goto-char (point-min))
    (search-forward from)
    (font-lock-fontify-region (match-beginning 0) (point-max))
    (goto-char (point-min))
    (search-forward search)
    (get-text-property (match-beginning 0) 'face)))

(defun carve-test--text-with-face (text face)
  "Open TEXT in `carve-mode\=', fontify, and return the text carrying FACE.
Every character whose `face\=' property is or contains FACE is concatenated, so
a rule that scopes only PART of a construct reports the part rather than a
bare nil - which is the difference between `\"two\=' and `\"two words\"\='."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-ensure)
    (let ((out ""))
      (dotimes (i (1- (point-max)))
        (let* ((pos (1+ i))
               (at (get-text-property pos 'face)))
          (when (or (eq at face) (and (listp at) (memq face at)))
            (setq out (concat out (buffer-substring-no-properties pos (1+ pos)))))))
      out)))

(defun carve-test--syntax-at (text search)
  "Open TEXT, fontify, and return the `syntax-table\=' property at SEARCH."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward search)
    (get-text-property (match-beginning 0) 'syntax-table)))

(defconst carve-test--separator-face 'font-lock-keyword-face
  "Face a csv/tsv separator always carries, so it is colored by default.")

(ert-deftest carve-test-delimited-fences ()
  (let ((csv "```csv\nPlan,Seats,Price per month\nStarter,1,\"$0\"\nTeam,10,\"$49, billed yearly\"\n```\n")
        (tsv "```tsv\nname\tprice, usd\n\"a\tb\"\t7\n```\n"))
    (should (carve-test--face-includes (carve-test--face-at csv ",Seats")
                                      carve-test--separator-face))
    (should (carve-test--face-includes (carve-test--face-at csv "\"$0\"")
                                      'font-lock-string-face))
    (should (carve-test--face-includes
             (carve-test--face-at csv "\"$49, billed yearly\"")
             'font-lock-string-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at csv ", billed")
                 carve-test--separator-face))
    (should (carve-test--face-includes (carve-test--face-at tsv "\tprice")
                                      carve-test--separator-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at tsv ", usd") carve-test--separator-face))
    (should (carve-test--face-includes (carve-test--face-at tsv "\"a\tb\"")
                                      'font-lock-string-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at tsv "\tb\"") carve-test--separator-face))))

;; Every non-separator character of a csv/tsv body carries a value face.
(ert-deftest carve-test-delimited-fence-fields-all-typed ()
  (dolist (case '(("```csv\nPlan,Seats\nStarter,1\n\"a\"\"b\",x y\n```\n" . ",\n")
                  ("```tsv\nPlan\tSeats\nStarter\t1\n```\n" . "\t\n")))
    (let* ((text (car case)) (seps (cdr case))
           (beg (+ (string-match "\n" text) 1))
           (end (string-match "\n```\n" text)))
      (with-temp-buffer
        (insert text)
        (carve-mode)
        (font-lock-ensure)
        (dotimes (i (- end beg))
          (let* ((pos (+ 1 beg i))
                 (ch (char-after pos))
                 (face (get-text-property pos 'face)))
            (unless (memq ch (string-to-list seps))
              (should (or (carve-test--face-includes face 'font-lock-variable-name-face)
                          (carve-test--face-includes face 'font-lock-string-face)
                          (carve-test--face-includes face 'font-lock-escape-face))))))
        (goto-char (point-min))
        (search-forward "Plan")
        (should (carve-test--face-includes
                 (get-text-property (match-beginning 0) 'face) 'bold))
        (search-forward "Starter")
        (should-not (carve-test--face-includes
                     (get-text-property (match-beginning 0) 'face) 'bold))))))

(ert-deftest carve-test-delimited-fence-quoted-records ()
  (let ((csv "```csv\n\"first\nsecond\",next\na\"b,plain\n\"a\"\"b\"extra,tail\n\"open\nlast"))
    (should (carve-test--face-includes
             (carve-test--face-at csv "second") 'font-lock-string-face))
    (should (carve-test--face-includes
             (carve-test--face-at csv "\"\"b")
             ;; Emacs 29 added the escape face; earlier releases fall back.
             (if (facep 'font-lock-escape-face)
                 'font-lock-escape-face
               'font-lock-string-face)))
    (should-not (carve-test--face-includes
                 (carve-test--face-at csv "\"b,plain") 'font-lock-string-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at csv "extra") 'font-lock-string-face))
    (should (carve-test--face-includes
             (carve-test--face-at csv "extra") 'font-lock-variable-name-face))
    (should (carve-test--face-includes
             (carve-test--face-at csv "last") 'font-lock-string-face))))

(ert-deftest carve-test-heading ()
  "An ATX heading's text is fontified with the heading face."
  (should (carve-test--face-includes
           (carve-test--face-at "# Welcome\n" "Welcome")
           'carve-heading-face)))

(ert-deftest carve-test-heading-marker ()
  "The leading `#' run of a heading is markup."
  (should (carve-test--face-includes
           (carve-test--face-at "### Setup\n" "###")
           'carve-markup-face)))

(ert-deftest carve-test-thematic-break-spellings ()
  "Every thematic-break spelling is markup, not prose.
This one passes before the indentation fix below; it pins the column-zero
behavior so a later rewrite of the rule cannot drop a spelling.  Carve 0.2
breaks are star runs only: `---' and `___' are text (U-044)."
  (dolist (line '("***" "*****"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat "a\n\n" line "\n\nb\n") line)
             'carve-markup-face)))
  (dolist (line '("---" "___"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (concat "a\n\n" line "\n\nb\n") line)
                 'carve-markup-face))))

(ert-deftest carve-test-thematic-break-indented ()
  "A break inside a container is still a break."
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  ***\n" "***")
           'carve-markup-face)))

(ert-deftest carve-test-spaced-thematic-break ()
  "`- - -' and `* * *' with single spaces are nested lists in 0.2 (U-045)."
  (dolist (line '("- - -" "* * *" "- - - -"))
    (should (equal (carve-test--text-with-face (concat "a\n\n" line "\n\nb\n")
                                               'carve-markup-face)
                   "")))
  ;; A wider gap is a nested list, and `_ _ _' is text.
  (should (carve-test--face-includes
           (carve-test--face-at "*  *  *\n" "*") 'carve-list-marker-face))
  (should-not (carve-test--face-at "a\n\n_ _ _\n" "_ _ _")))

(ert-deftest carve-test-frontmatter-without-closer-runs-to-the-end ()
  "A first-line opener with no closer claims the whole buffer (carve#5016)."
  (should (carve-test--face-includes
           (carve-test--face-at "---\ntitle: x\n\n# Not a heading\n" "# Not")
           'carve-frontmatter-face))
  (should (carve-test--face-includes
           (carve-test--face-at-in-region "---\na: 1\n\nb\n\n%% c\n" "%% c" "b")
           'carve-frontmatter-face)))

(ert-deftest carve-test-frontmatter-opener-spelling ()
  "The opener takes one optional space and a letter-or-digit token."
  (dolist (src '("---yaml\na\n---\n" "--- toml\na\n---\n" "--- json5\na\n---\n"))
    (should (carve-test--face-includes (carve-test--face-at src "a\n")
                                       'carve-frontmatter-face)))
  (should-not (carve-test--face-includes
               (carve-test--face-at "---  yaml\na\n---\n" "a\n")
               'carve-frontmatter-face)))

(ert-deftest carve-test-later-metadata-block ()
  "A typed opener below a blank line or attribute lines opens a block (C2-B-232)."
  (dolist (above '("Intro.\n\n" "# H\n\n" "- a\n\n" "> q\n\n" "```\nc\n```\n\n"
                   "{#k .c}\n" "# H\n{.c}\n" "::: d\nx\n:::\n\n"))
    (dolist (opener '("---yaml" "---toml" "--- json"))
      (let ((text (concat above opener "\ntitle: *b* %% c\n\n```\n---\n\n*after*\n")))
        (dolist (part (list opener "title" "*b*" "%% c" "```\n---" "---\n\n*after"))
          (should (carve-test--face-includes
                   (with-temp-buffer
                     (insert text)
                     (carve-mode)
                     (font-lock-ensure)
                     (goto-char (1+ (length above)))
                     (search-forward part)
                     (get-text-property (match-beginning 0) 'face))
                   'carve-frontmatter-face)))
        (should (carve-test--face-includes (carve-test--face-at text "after")
                                           'carve-bold-face))))))

(ert-deftest carve-test-later-metadata-opener-that-is-text ()
  "Without the separation, the format or the top level the opener is text."
  (dolist (text '("Intro.\n---yaml\na: 1\n---\n"
                  "Intro.\n{.c}\n---yaml\na: 1\n---\n"
                  "> q\n{.c}\n---yaml\na: 1\n---\n"
                  "- a\n---yaml\na: 1\n---\n"
                  "Intro.\n\n---\na: 1\n---\n"
                  "Intro.\n\n ---yaml\na: 1\n---\n"
                  "Intro.\n\n> ---yaml\n> a: 1\n> ---\n"
                  "- a\n\n  ---yaml\n  a: 1\n  ---\n"
                  "[^n]: a\n\n  ---yaml\n  a: 1\n  ---\n"
                  "::: d\n\n---yaml\na: 1\n---\n\n:::\n"
                  ":::note\n\n---yaml\na: 1\n---\n\n:::\n"
                  "%%%\n\n---yaml\na: 1\n---\n%%%\n"
                  "%%%\n\n---yaml\na: 1\n---\n"))
    (should-not (carve-test--face-includes (carve-test--face-at text "a: 1")
                                           'carve-frontmatter-face))))

(ert-deftest carve-test-later-metadata-unclosed-runs-to-the-end ()
  "An unclosed later block claims the rest, also for a later font-lock region."
  (let ((text "Intro.\n\n---yaml\na: 1\n\n# No heading\n\n%% c\n"))
    (dolist (search '("# No" "%% c"))
      (should (carve-test--face-includes (carve-test--face-at text search)
                                         'carve-frontmatter-face))
      (should (carve-test--face-includes
               (carve-test--face-at-in-region text search search)
               'carve-frontmatter-face)))))

(ert-deftest carve-test-later-metadata-in-a-later-region ()
  "A closed block is painted whole when font-lock starts inside it."
  (let ((text "Intro.\n\n---yaml\na: 1\n\nb: *x*\n---\n\n*y*\n"))
    (should (carve-test--face-includes (carve-test--face-at-in-region text "*x*" "b:")
                                       'carve-frontmatter-face))
    (should (carve-test--face-includes (carve-test--face-at-in-region text "y*" "b:")
                                       'carve-bold-face))))

(ert-deftest carve-test-block-directly-below-metadata ()
  "The closer ends the block, so the next line can open a heading."
  (dolist (text '("---\na: 1\n---\n# H\n" "x\n\n---yaml\na: 1\n\nb: 1\n---\n# H\n"))
    (should (carve-test--face-includes (carve-test--face-at text "H\n")
                                       'carve-heading-face))))

(ert-deftest carve-test-frontmatter-keeps-its-own-face ()
  "The break rule does not steal the front-matter delimiters."
  (should (carve-test--face-includes
           (carve-test--face-at "---\ntitle: Doc\n---\n\nText\n" "title: Doc")
           'carve-frontmatter-face)))

(ert-deftest carve-test-ordered-list-marker ()
  "A valued ordered marker is a list marker."
  (should (carve-test--face-includes
           (carve-test--face-at "1. first\n" "1.")
           'carve-list-marker-face)))

(ert-deftest carve-test-bare-dot-ordered-marker ()
  "A bare `.' continues an ordered sequence (carve#472), so it is a marker."
  (should (carve-test--face-includes
           (carve-test--face-at ". first\n. second\n" ". first")
           'carve-list-marker-face)))

(ert-deftest carve-test-bare-dot-marker-with-attributes ()
  "A marker glued to an attribute block is still a marker."
  (should (carve-test--face-includes
           (carve-test--face-at ".{#x} attributed\n" ".{")
           'carve-list-marker-face)))

(ert-deftest carve-test-bold ()
  "A `*bold*' span is fontified bold."
  (should (carve-test--face-includes
           (carve-test--face-at "this is *bold* text\n" "*bold*")
           'carve-bold-face)))

(ert-deftest carve-test-italic ()
  "A `/italic/' span is fontified italic."
  (should (carve-test--face-includes
           (carve-test--face-at "an /italic/ word\n" "/italic/")
           'carve-italic-face)))

(ert-deftest carve-test-highlight ()
  "A `{=highlight=}' span is fontified with the highlight face.
The bare `=marked=' is text in 0.2 (U-067)."
  (should (carve-test--face-includes
           (carve-test--face-at "see {=marked=} here\n" "marked")
           'carve-highlight-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "see =marked= here\n" "=marked=")
               'carve-highlight-face)))

(ert-deftest carve-test-inline-code ()
  "An inline code span is fontified with the code face."
  (should (carve-test--face-includes
           (carve-test--face-at "run `npm install` now\n" "`npm install`")
           'carve-code-face)))

(ert-deftest carve-test-code-fence ()
  "Body text inside a fenced code block is fontified as code."
  (should (carve-test--face-includes
           (carve-test--face-at "```python\nprint(1)\n```\n" "print(1)")
           'carve-code-face)))

(ert-deftest carve-test-code-fence-not-heading ()
  "A `#' line inside a code fence is code, not a heading."
  (should (carve-test--face-includes
           (carve-test--face-at "```\n# not a heading\n```\n" "# not")
           'carve-code-face)))

(ert-deftest carve-test-comment ()
  "A `%%' line is a comment (the text after the delimiter)."
  (should (carve-test--face-includes
           (carve-test--face-at "%% a line comment\n" "a line comment")
           'font-lock-comment-face)))

(ert-deftest carve-test-inline-comment ()
  "A `{% ... %}' run is a comment (markup-carve/carve#1239)."
  (should (carve-test--face-includes
           (carve-test--face-at "a {% hidden note %} b\n" "hidden note")
           'font-lock-comment-face)))

(ert-deftest carve-test-inline-comment-hides-emphasis ()
  "Emphasis inside an inline comment is not fontified as emphasis."
  (should (carve-test--face-includes
           (carve-test--face-at "{% *not bold* %}\n" "not bold")
           'font-lock-comment-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "{% *not bold* %}\n" "not bold")
               'carve-bold-face)))

(ert-deftest carve-test-inline-comment-inside-code-stays-code ()
  "A `{%' inside a code span stays code."
  (should (carve-test--face-includes
           (carve-test--face-at "`{% stays code %}`\n" "stays code")
           'carve-code-face)))

(ert-deftest carve-test-link-url ()
  "A link URL is fontified with the URL face."
  (should (carve-test--face-includes
           (carve-test--face-at "see [Djot](https://djot.net) ok\n" "https://djot.net")
           'carve-url-face)))

(ert-deftest carve-test-link-text ()
  "Link text is fontified with the link-text face."
  (should (carve-test--face-includes
           (carve-test--face-at "see [Djot](https://djot.net) ok\n" "Djot")
           'carve-link-text-face)))

(ert-deftest carve-test-div ()
  "A `:::' admonition fence is fontified with the admonition face."
  (should (carve-test--face-includes
           (carve-test--face-at "::: note\nbody\n:::\n" ":::")
           'carve-admonition-face)))

(ert-deftest carve-test-blockquote ()
  "A `>' blockquote marker is fontified."
  (should (carve-test--face-includes
           (carve-test--face-at "> quoted line\n" ">")
           'carve-blockquote-face)))

(ert-deftest carve-test-markers-need-content ()
  "MARKER REQUIRES CONTENT (markup-carve/carve#513).

A marker followed by whitespace only is prose: carve-rs renders `- ' as
`<p>-</p>'.  The bare dot is not an exception - it may drop its VALUE, the
number, but a dot and a space still render as `<p>.</p>'.

Only spaces and tabs separate a marker from its content, so a heading whose
content starts with a non-ASCII space is still a heading."
  ;; A RUN of spaces is not content either - `one-or-more not-newline' matched
  ;; those spaces and made the separator do the content's job.
  (dolist (src '("# " "#  " "- " "-  " "1. " ". " "^ " ":: "))
    (should-not (carve-test--face-at (concat src "\n") (substring src 0 1))))
  (should (carve-test--face-includes
           (carve-test--face-at "# H\n" "#") 'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n" "-") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at ". bare\n" ".") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "# \u00a0Title\n" "#") 'carve-markup-face))
  ;; An empty task item is a plain bullet holding the literal `[ ]', with no
  ;; checkbox: carve-rs and carve-js both render `<ul><li>[ ]</li></ul>'.
  (should (carve-test--face-includes
           (carve-test--face-at "- [ ] \n" "-") 'carve-list-marker-face))
  (should-not (carve-test--face-at "- [ ] \n" "["))
  (should (carve-test--face-includes
           (carve-test--face-at "- [x] done\n" "[") 'carve-markup-face)))

(ert-deftest carve-test-blockquote-needs-a-space ()
  "A `>' with no space after it is prose, not a blockquote marker.

Verified against carve-rs: `>no space', `>>x', `>> x' and `>\tx' all render as
paragraphs.  `>>' is not a nested marker - that is written `> > x', a space per
marker - and a tab does not separate (markup-carve/carve#525)."
  (dolist (src '(">no space\n" ">>x\n" ">> x\n" ">\tx\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src ">")
                 'carve-blockquote-face)))
  ;; A bare `>' alone on its line is still a marker.
  (should (carve-test--face-includes
           (carve-test--face-at ">\n" ">")
           'carve-blockquote-face)))

(ert-deftest carve-test-attribute-line ()
  "A standalone `{#id .class}' line is an attribute line."
  (should (carve-test--face-includes
           (carve-test--face-at "{#intro .featured}\n# Title\n" "{#intro")
           'carve-attribute-face)))

(ert-deftest carve-test-inline-attributes-require-a-glued-element ()
  "Attribute faces follow only possible inline element closers."
  (dolist (src '("[x]{.c}" "[x](u){.c}" "![a](i){.c}" "*b*{.c}"
                 "/i/{.c}" "_u_{.c}" "~s~{.c}" "=h={.c}"
                 "`c`{.c}" "{^s^}{.c}" "{,s,}{.c}"
                 "<https://a.b>{.c}" ":sym:{.c}" "[^1]{.c}"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat src "\n") "{.c}")
             'carve-attribute-face)))
  (dolist (src '("word{.c}" "a {.c} b" "*b* {.c}" "{.c} x"
                 "\"q\"{.c}"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (concat src "\n") "{.c}")
                 'carve-attribute-face))))

(ert-deftest carve-test-block-attributes-require-attached-position ()
  "Attribute faces follow attached table rows, list markers, and containers."
  (dolist (src '("| a | b |{.c}" "-{.c} item" "*{.c} item"
                 "1.{.c} item" "1){.c} item" "a.{.c} item"
                 ".{#x} attributed" "iv.{.c} item" "IV){.c} item"
                 "  > -{.c} item" "> | a | b |{.c}  "
                 "> {.c}\n> x" "> > {.c}  " "- {.c}\n  x"
                 "  {.c}"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat src "\n")
                                  (if (string-match-p "{#x}" src) "{#x}" "{.c}"))
             'carve-attribute-face)))
  ;; An attribute line under item text is lazy text in 0.2 (U-003).
  (dolist (src '("+{.c} item" ": {.c} def" "| a | b | {.c}" "- item\n  {.c}"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (concat src "\n") "{.c}")
                 'carve-attribute-face))))

(ert-deftest carve-test-inline-attribute-known-closer-gaps ()
  "A preceding closer alone also accepts these text cases."
  (dolist (src '("f(u){.c}" "$`x`{.c}" "x\\*{.c}"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat src "\n") "{.c}")
             'carve-attribute-face))))

(ert-deftest carve-test-table-header ()
  "A `|=' table header marker is fontified with the table face."
  (should (carve-test--face-includes
           (carve-test--face-at "|= Fruit |= Price |\n" "|=")
           'carve-table-face)))

(ert-deftest carve-test-table-braced-alignment ()
  "A cell's alignment block is table markup (carve#5091 D3)."
  (should (equal (carve-test--text-with-face
                  "|={>} Price |={~v .x} B |\n|{?^} 3 | 4 |\n" 'carve-table-face)
                 "|={>}|={~v .x}||{?^}||"))
  ;; The glued 0.1 prefix is cell text in 0.2 (U-056).
  (should (equal (carve-test--text-with-face "|=> Price |<^ x |\n" 'carve-table-face)
                 "|=||")))

(ert-deftest carve-test-table-header-mark-needs-a-separator ()
  (dolist (case '(("|=SUM(A1)|\n" . "||") ("|=H|\n" . "||") ("|=| a |\n" . "|=||") ("| a |=<|\n" . "||=<|")
                  ("|=\tH |\n" . "|=|") ("|={.x} H |= I |\n" . "|=|=|")))
    (should (equal (carve-test--text-with-face (car case) 'carve-table-face)
                   (cdr case)))))

(ert-deftest carve-test-table-row-with-attributes-or-a-comment ()
  (dolist (src '("| A | B |{.r}\n" "| A | B | {.r}\n" "| A | B | %% note\n"
                 "> | A | B |{.r}\n" "| A | B |{x=\"|\"}\n"))
    (should (equal (carve-test--text-with-face src 'carve-table-face) "|||")))
  (dolist (src '("| a \\|\n" "text\n> | A |\n" "| A | B | %% x | y\n" "| a |{>}\n"))
    (should (equal (carve-test--text-with-face src 'carve-table-face) ""))))

(ert-deftest carve-test-table-pipes-in-a-cell-are-text ()
  (dolist (case '(("| `a | b` | c |\n" . "|||") ("| ``a ` | b`` | c |\n" . "|||")
                  ("| a \\| b | c |\n" . "|||") ("| a \\\\| b |\n" . "|||")
                  ("| \\`a | b` |\n" . "|||") ("| `a | b |\n" . "|||")
                  ("| a |\n+ `x | y` |\n" . "||+|")))
    (should (equal (carve-test--text-with-face (car case) 'carve-table-face)
                   (cdr case)))))

(ert-deftest carve-test-table-span-markers ()
  (dolist (case '(("| A | < | C |\n| B | D | ^ |\n" . "||<|||||^|")
                  ("| a |<|<|\n" . "||<|<|")
                  ("| a |\n%% note\n|{.x}^ |\n" . "|||^|")
                  ("> | a |\n> |= ^ |\n" . "|||=^|")
                  ;; Nothing to merge with, or more than the marker.
                  ("| < | b |\n" . "|||") ("| ^ | b |\n" . "|||")
                  ("| a |\n\n| ^ |\n" . "||||") ("> | a |\n| ^ |\n" . "||||")
                  ("| a | < b |\n| ^ c |\n" . "|||||")
                  ("| a | b |\n| ^ | < |\n" . "||||^||")
                  ("| a |\n+ ^ |\n" . "||+|")
                  ("| C |{# hello #} < |\n" . "|||")
                  ("| C |{.r}{.s}< |\n" . "||<|") ("| C |{.r}{>}< |\n" . "|||") ("| C |{>.}< |\n" . "|||")
                  ("| C |{title=\"x\\|y\"}< |\n" . "||<|")
                  ("| C |{title=\"x|y\"}< |\n" . "||||")
                  ("| C |{> title=\"x|y\"}< |\n" . "||||")
                  ("| C |{>.x}{.r}< |\n" . "||{>.x}<|")
                  ("| A | B |\n| a= ^ | < |\n" . "|||||<|")))
    (should (equal (carve-test--text-with-face (car case) 'carve-table-face)
                   (cdr case)))))

(ert-deftest carve-test-table-continuation-needs-a-row ()
  (should (equal (carve-test--text-with-face "text\n+ a | b |\n" 'carve-table-face) ""))
  (should (equal (carve-test--text-with-face "| a | b |\n+ c | d |\n+ e |\n"
                                             'carve-table-face)
                 "|||+||+|"))
  (dolist (case '(("| a \\|\n+ b |\n" . "") ("| A |\n> + B |\n" . "||")
                  ("| A |\n%% note\n+ B |\n" . "||+|")
                  ("| A |\n+ x \\|\n%% note\n+ B |\n" . "||")
                  ("- > | A |\n  > + B |\n" . "||+|")
                  ("- - > | A |\n > + C |\n" . "||")
                  ("  - | A |\n\t+ B |\n" . "||+|")
                  ("-{title=\"a > b\"} | A |\n  + B |\n" . "||+|")
                  ("> | A |\n%% note\n> + B |\n" . "||+|")
                  ("| A |\n\n+ B |\n" . "||")
                  ("| x | y |\n+ a |= b |\n" . "|||+||")
                  ("| x | y |\n+ a |{>} b |\n" . "|||+||")))
    (should (equal (carve-test--text-with-face (car case) 'carve-table-face)
                   (cdr case)))))

(ert-deftest carve-test-table-continuation-ignores-the-narrowing ()
  (with-temp-buffer
    (insert "| A |\n+ B |\n")
    (carve-mode)
    (forward-line -1)
    (save-restriction
      (narrow-to-region (point) (point-max))
      (should (carve--table-continuation-p)))))

(ert-deftest carve-test-table-continuation-ignores-the-tab-width ()
  (dolist (width '(2 8))
    (with-temp-buffer
      (insert "  - | A |\n\t+ B |\n")
      (carve-mode)
      (setq tab-width width)
      (forward-line -1)
      (should (carve--table-continuation-p)))))

(ert-deftest carve-test-table-continuations-are-looked-up-once ()
  "Lines that only look like continuation rows do not reread each other."
  (with-temp-buffer
    (dotimes (_ 200) (insert "+ a |\n"))
    (carve-mode)
    (let ((calls 0)
          (depth (symbol-function 'carve--quote-depth)))
      (cl-letf (((symbol-function 'carve--quote-depth)
                 (lambda () (setq calls (1+ calls)) (funcall depth))))
        (goto-char (point-min))
        (while (not (eobp))
          (should-not (carve--table-continuation-p))
          (forward-line 1)))
      (should (< calls 1000)))))

(ert-deftest carve-test-new-table-row-frees-the-prose-above ()
  (with-temp-buffer
    (insert "a `x %% y\n| abc\nend` z\n")
    (carve-mode)
    (font-lock-ensure)
    (syntax-ppss (point-max))
    (goto-char (point-min))
    (search-forward "abc")
    (insert " |")
    (syntax-ppss (point-max))
    (goto-char (point-min))
    (search-forward "y")
    (should (nth 4 (syntax-ppss)))))

(ert-deftest carve-test-footnote-ref ()
  "A `[^id]' footnote reference is fontified."
  (should (carve-test--face-includes
           (carve-test--face-at "a fact[^fn] here\n" "[^fn]")
           'carve-footnote-face)))

(ert-deftest carve-test-math-inline ()
  "Inline math `$`...`' is fontified with the math face."
  (should (carve-test--face-includes
           (carve-test--face-at "energy $`E=mc^2` ok\n" "$`E=mc^2`")
           'carve-math-face)))

(ert-deftest carve-test-inline-literal ()
  "An inline literal `!`...`' is fontified with the code face."
  (should (carve-test--face-includes
           (carve-test--face-at "the word !`/kaet/` ok\n" "!`/kaet/`")
           'carve-code-face)))

(ert-deftest carve-test-image ()
  "An image source is fontified with the URL face."
  (should (carve-test--face-includes
           (carve-test--face-at "![Apollo](apollo.jpg) cap\n" "apollo.jpg")
           'carve-url-face)))

(ert-deftest carve-test-include-directive-path ()
  "A `{{ path }}' directive fontifies its path as a path."
  (should (carve-test--face-includes
           (carve-test--face-at "See {{ ch.crv }} here\n" "ch.crv")
           'carve-include-face)))

(ert-deftest carve-test-include-directive-selector-is-not-a-tag ()
  "A directive's `#section' is a selector, not a hashtag.

The whole point of the rule: `#word' IS a tag everywhere else, so before the
directive had a keyword of its own the selector inside a path was fontified as
one."
  (let ((face (carve-test--face-at "See {{ ch.crv#intro }} here\n" "#intro")))
    (should (carve-test--face-includes face 'carve-include-section-face))
    (should-not (carve-test--face-includes face 'carve-tag-face))))

(ert-deftest carve-test-include-directive-tight-option-is-not-a-mention ()
  "An option whose `@\' touches the path is still an option.

markup-carve/carve#2775 converged the spellings, and a selector or an option
needs no whitespace before its marker.  The path scan stops at `#\', `@\',
`}\' and whitespace alike, so this holds without a rule per spelling - but the
option test above is written WITH the pad, so nothing here could show it."
  (let ((face (carve-test--face-at "See {{ ch.crv@shift:auto }} here\n" "@shift")))
    (should (carve-test--face-includes face 'carve-include-option-face))
    (should-not (carve-test--face-includes face 'carve-mention-face))))

(ert-deftest carve-test-include-directive-quoted-path-touching-a-selector ()
  "A quoted path closes on its own quote, so a selector may touch it."
  (let* ((text "See {{ \"a ch.crv\"#intro }} here\n")
         (face (carve-test--face-at text "#intro")))
    (should (carve-test--face-includes face 'carve-include-section-face))
    (should-not (carve-test--face-includes face 'carve-tag-face))))

(ert-deftest carve-test-include-directive-selector-keeps-its-case ()
  "Both cases of a selector are the directive\'s, not the tag rule\'s.

Ids compare case exactly from carve 0.1.8, so `#Intro\' and `#intro\' are
different selectors.  The face is the same either way; what matters is that the
directive claims both rather than leaving one to the tag keyword."
  (dolist (selector (list "#Intro" "#intro"))
    (let ((face (carve-test--face-at
                 (format "See {{ ch.crv%s }} here\n" selector) selector)))
      (should (carve-test--face-includes face 'carve-include-section-face))
      (should-not (carve-test--face-includes face 'carve-tag-face)))))

(ert-deftest carve-test-include-directive-option-is-not-a-mention ()
  "A directive's option name is a parameter, not a mention."
  (let ((face (carve-test--face-at "See {{ ch.crv @shift:auto }} here\n" "@shift")))
    (should (carve-test--face-includes face 'carve-include-option-face))
    (should-not (carve-test--face-includes face 'carve-mention-face))))

(ert-deftest carve-test-include-directive-option-value ()
  "A directive's option value is fontified separately from its name."
  (should (carve-test--face-includes
           (carve-test--face-at "See {{ ch.crv @shift:auto }} here\n" "auto")
           'carve-include-value-face)))

(ert-deftest carve-test-include-directive-quoted-option-value ()
  "A quoted option value is one value, spaces and all.

An option value is an `attribute_value\=', which the grammar admits in a quoted
form, so a rule reading it as a run of non-space characters scoped `\"two\=' and
left `words\"\=' out of the option (markup-carve/emacs-carve#35)."
  (should (equal "\"two words\""
                 (carve-test--text-with-face
                  "See {{ ch.crv @label:\"two words\" }} here\n"
                  'carve-include-value-face)))
  (should (equal "'two words'"
                 (carve-test--text-with-face
                  "See {{ ch.crv @label:'two words' }} here\n"
                  'carve-include-value-face))))

(ert-deftest carve-test-include-directive-quoted-value-holds-the-other-quote ()
  "Each quote character admits the other one inside it."
  (should (equal "\"it's here\""
                 (carve-test--text-with-face
                  "See {{ ch.crv @label:\"it's here\" }} here\n"
                  'carve-include-value-face)))
  (should (equal "'say \"hi\"'"
                 (carve-test--text-with-face
                  "See {{ ch.crv @label:'say \"hi\"' }} here\n"
                  'carve-include-value-face))))

(ert-deftest carve-test-include-directive-option-shape-inside-a-value ()
  "A colon or an option-shaped token inside a quoted value belongs to the value.

Admitting quoted values is what makes this reachable: before it, no value could
contain a colon at all."
  (let ((text "See {{ ch.crv @label:\"a @x:y b\" }} here\n"))
    (should (equal "\"a @x:y b\""
                   (carve-test--text-with-face text 'carve-include-value-face)))
    (should (equal "@label"
                   (carve-test--text-with-face text 'carve-include-option-face)))))

(ert-deftest carve-test-include-directive-unterminated-quote-falls-back ()
  "An unterminated quote reads as the unquoted run and still stops at the space.

It must never pair with a quote further along and swallow what is between: the
processor leaves a malformed directive as text, and this is what rules out the
wider spelling that would otherwise pass every case above."
  (should (equal "\"two"
                 (carve-test--text-with-face
                  "See {{ ch.crv @label:\"two words }} here\n"
                  'carve-include-value-face))))

(ert-deftest carve-test-include-directive-quoted-value-holds-the-pair ()
  "A quoted value may contain the `}}' pair, and the closer is the pair AFTER it.

markup-carve/carve#2013.  The tail of the old regexp was a run of characters
that could not span a `}' at all, so the directive ended at the pair INSIDE the
value and `b\" }} end' fell out of it as prose."
  (let ((text "See {{ ch.crv @label:\"a }} b\" }} end\n"))
    (should (equal "\"a }} b\""
                   (carve-test--text-with-face text 'carve-include-value-face)))
    ;; The closer is the second pair: the first one carries the VALUE face, so
    ;; only one pair is left for the delimiter.
    (should (equal "{{:}}"
                   (carve-test--text-with-face text 'carve-markup-face)))
    (should-not (carve-test--face-includes
                 (carve-test--face-at text "end") 'carve-include-value-face))))

(ert-deftest carve-test-include-directive-quoted-path-holds-the-pair ()
  "A quoted PATH may contain the pair too, and what follows stays in the directive.

The path half fails the same way and costs more when it does: the directive
ending mid-string hands the option name back to the mention rule, which is the
shredding this keyword exists to prevent."
  (let ((text "See {{ \"a }} b.crv\" @k:v }} end\n"))
    (should (equal "\"a }} b.crv\""
                   (carve-test--text-with-face text 'carve-include-face)))
    (let ((face (carve-test--face-at text "@k")))
      (should (carve-test--face-includes face 'carve-include-option-face))
      (should-not (carve-test--face-includes face 'carve-mention-face)))))

(ert-deftest carve-test-include-directive-unterminated-quote-closes-at-the-first-pair ()
  "An unterminated quote opens no run, so the closer is again the FIRST pair.

This is the half the old bound got right, and the half a wider tail would lose:
a tail that swallowed the rest of the line would find no closer at all and the
option name would fall back to the mention rule."
  (let ((text "See {{ ch.crv @label:\"two words }} then #topic\n"))
    (should (equal "\"two"
                   (carve-test--text-with-face text 'carve-include-value-face)))
    (should (carve-test--face-includes
             (carve-test--face-at text "#topic") 'carve-tag-face))
    (should (carve-test--face-includes
             (carve-test--face-at text "@label") 'carve-include-option-face))))

(ert-deftest carve-test-include-directive-anchored-matchers-run-over-a-widened-tail ()
  "Both option slots are still scoped when the first value holds the pair.

The option matchers are ANCHORED into group 4, so they only run at all when the
pre-form rewinds point into the tail the matcher reports - and they only reach
the second slot when that tail reaches past the pair inside the first.  Without
this, every assertion above could pass on a tail that stopped one slot short."
  (let ((text "See {{ ch.crv @a:\"x }} y\" @b:\"p q\" }} here\n"))
    (should (equal "\"x }} y\"\"p q\""
                   (carve-test--text-with-face text 'carve-include-value-face)))
    (should (equal "@a@b"
                   (carve-test--text-with-face text 'carve-include-option-face)))))

(ert-deftest carve-test-include-directive-every-option-slot-is-scoped ()
  "Both slots of a two-option directive are scoped.

The value rule is an ANCHORED matcher, so it only runs at all when the pre-form
rewinds point to the tail - and only reaches a second slot when it loops.  A
matcher that never ran would leave both values bare and every assertion above
would be checking nothing."
  (let ((text "See {{ ch.crv @a:\"x y\" @b:\"p q\" }} here\n"))
    (should (equal "\"x y\"\"p q\""
                   (carve-test--text-with-face text 'carve-include-value-face)))
    (should (equal "@a@b"
                   (carve-test--text-with-face text 'carve-include-option-face)))))

(ert-deftest carve-test-include-directive-a-quoted-path-stops-at-the-newline ()
  "A quoted path does not pair with a quote on a later line.

`quoted_include_path\=' is `character - (?\" | newline)\=', so an unterminated
quote leaves the text alone rather than painting everything down to the next
one as a directive."
  (let ((text "See {{ \"a\nnot a directive *bold* here\nb\" }} end\n"))
    (should (equal "" (carve-test--text-with-face text 'carve-include-face)))
    (should (carve-test--face-includes
             (carve-test--face-at text "bold") 'carve-bold-face))))

(ert-deftest carve-test-include-directive-in-a-code-span-stays-code ()
  "A directive inside a code span keeps the code face."
  (should (carve-test--face-includes
           (carve-test--face-at "a `{{ ch.crv }}` b\n" "{{ ch.crv }}")
           'carve-code-face)))

(ert-deftest carve-test-a-tag-after-a-directive-is-still-a-tag ()
  "The selector rule is bounded by the directive, not by the line.

An anchored matcher running to end of line would read a `#word' written AFTER
the closing braces as a selector."
  (should (carve-test--face-includes
           (carve-test--face-at "{{ ch.crv }} then #topic\n" "#topic")
           'carve-tag-face)))

(ert-deftest carve-test-tag ()
  "A `#tag' at a word boundary is fontified as a tag."
  (should (carve-test--face-includes
           (carve-test--face-at "see #release here\n" "#release")
           'carve-tag-face)))

(ert-deftest carve-test-mention ()
  "An `@mention' at a word boundary is fontified."
  (should (carve-test--face-includes
           (carve-test--face-at "hi @alice there\n" "@alice")
           'carve-mention-face)))

(ert-deftest carve-test-mention-and-tag-end-before-a-trailing-dot ()
  "A dot is interior to a name; a trailing one is sentence punctuation."
  (should (equal (carve-test--text-with-face "ping @markus. ok\n" 'carve-mention-face)
                 "@markus"))
  (should (equal (carve-test--text-with-face "hi @john.doe there\n" 'carve-mention-face)
                 "@john.doe"))
  (should (equal (carve-test--text-with-face "see #release-1.0.\n" 'carve-tag-face)
                 "#release-1.0")))

(ert-deftest carve-test-mention-and-tag-need-a-letter ()
  "A name with no ASCII letter is text (carve#4809)."
  (should (equal (carve-test--text-with-face "issue #123 and @5 but #v2\n"
                                             'carve-tag-face)
                 "#v2"))
  (should (equal (carve-test--text-with-face "@5 then @a1\n" 'carve-mention-face)
                 "@a1")))

(ert-deftest carve-test-initials-are-not-list-markers ()
  "A capital letter or roman marker with a dot needs two spaces."
  (should-not (carve-test--face-at "J. R. R. Tolkien wrote it\n" "J."))
  (should-not (carve-test--face-at "IV. x\n" "IV."))
  (should-not (carve-test--face-at "ab. x\n" "ab."))
  (should (carve-test--face-includes
           (carve-test--face-at "A.  first\n" "A.") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a. first\n" "a.") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "iv. fourth\n" "iv.") 'carve-list-marker-face))
  ;; Digit and `)' markers keep the single space.
  (should (carve-test--face-includes
           (carve-test--face-at "10. x\n" "10.") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a) x\n" "a)") 'carve-list-marker-face)))

(ert-deftest carve-test-symbol ()
  "A `:name:' symbol shortcode at a word boundary is fontified."
  (should (carve-test--face-includes
           (carve-test--face-at "a :rocket: here\n" ":rocket:")
           'carve-symbol-face)))

(ert-deftest carve-test-citation-key ()
  "The @key inside a citation group is fontified as a mention."
  (should (carve-test--face-includes
           (carve-test--face-at "See [@smith2023] for details.\n" "@smith2023")
           'carve-mention-face)))

(ert-deftest carve-test-citation-integral ()
  "A leading `+' in a citation group is fontified."
  (should (carve-test--face-includes
           (carve-test--face-at "Proved in [+@jones2020, p. 5].\n" "+")
           'carve-mention-face)))

(ert-deftest carve-test-callout-marker ()
  "A `<N>' code callout marker is fontified as markup."
  (should (carve-test--face-includes
           (carve-test--face-at "    x = 1  <1>\n" "<1>")
           'carve-markup-face)))

(ert-deftest carve-test-braced-superscript ()
  "A braced `{^...^}' superscript is fontified as markup."
  (should (carve-test--face-includes
           (carve-test--face-at "energy mc{^2^} here\n" "{^2^}")
           'carve-markup-face)))

(ert-deftest carve-test-braced-subscript ()
  "A braced `{,...,}' subscript is fontified as markup."
  (should (carve-test--face-includes
           (carve-test--face-at "water H{,2,}O here\n" "{,2,}")
           'carve-markup-face)))

(ert-deftest carve-test-bare-caret-is-literal ()
  "A bare `^text^' is literal text, not superscript markup."
  (should-not (carve-test--face-includes
               (carve-test--face-at "a ^literal^ caret\n" "^literal^")
               'carve-markup-face)))

(ert-deftest carve-test-bare-comma-is-literal ()
  "A bare `,text,' is literal text, not subscript markup."
  (should-not (carve-test--face-includes
               (carve-test--face-at "a ,literal, comma\n" ",literal,")
               'carve-markup-face)))

(ert-deftest carve-test-critic ()
  "A CriticMarkup insertion is fontified with the critic face."
  (should (carve-test--face-includes
           (carve-test--face-at "a {+new+} word\n" "{+new+}")
           'carve-critic-face)))

(ert-deftest carve-test-imenu ()
  "The imenu index lists headings."
  (with-temp-buffer
    (insert "# One\n\nbody\n\n## Two\n")
    (carve-mode)
    (font-lock-ensure)
    (let ((index (carve--imenu-create-index)))
      (should (assoc "One" index))
      (should (assoc " Two" index)))))

(ert-deftest carve-test-mode-loads ()
  "Enabling `carve-mode' sets the expected locals."
  (with-temp-buffer
    (carve-mode)
    (should (equal comment-start "%% "))
    (should (eq major-mode 'carve-mode))
    (should (eq imenu-create-index-function #'carve--imenu-create-index))))

;;;; An unterminated fence (markup-carve/emacs-carve#27)

;; The mode used to paint an unterminated opener's own line and nothing else,
;; so every markup character below it stayed live inside a block the engine
;; renders as code.  Measured on the engine, which is what settles it rather
;; than preference:
;;
;;     ```                     -> <pre><code>a *b* c
;;     a *b* c
;;                                    d *e* f
;;     d *e* f                 </code></pre>
;;
;; one `code_block' holding the rest of the document.  Indented at the top
;; level the SAME shape is not a block at all - it parses to a paragraph
;; holding an inline `code' span - so the two cases are pinned apart here.

(ert-deftest carve-test-unterminated-fence-paints-its-body ()
  "A column-zero unterminated fence paints its body, not just its opener line."
  ;; A tilde run is no fence in 0.2 (U-116).
  (dolist (fence '("```" "````"))
    (let ((src (concat fence "\na *b* c\n\nd *e* f\n")))
      ;; BOTH runs, and the second is the one that matters: the body crosses a
      ;; BLANK LINE, which is where every paragraph-bounded rule in this mode
      ;; stops.  Checking only the first line would pass on a fix that painted
      ;; one line further and stopped.
      (should (carve-test--face-includes
               (carve-test--face-at src "*b*") 'carve-code-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*e*") 'carve-code-face))
      ;; ... and NOT as the emphasis it used to come back as.
      (should-not (carve-test--face-includes
                   (carve-test--face-at src "*e*") 'carve-bold-face)))))

(ert-deftest carve-test-indented-fence-closes-at-another-indent ()
  "The shifted closer ends the code block before the next paragraph."
  (let ((src "  ```\n*b*\n   ```\n\n*c*\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*b*") 'carve-code-face))
    (should (carve-test--face-includes
             (carve-test--face-at src "*c*") 'carve-bold-face))))

(ert-deftest carve-test-unterminated-fence-a-closed-indented-fence-still-is-one ()
  "A TERMINATED indented fence keeps its body, which is the documented behavior.
The fix above narrows the UNTERMINATED case only; this pins that it narrowed
nothing else."
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  ```\n  a *b* c\n  ```\n" "*b*")
           'carve-code-face)))

(ert-deftest carve-test-unterminated-fence-survives-a-partial-region ()
  "Fontifying only a LATER paragraph still finds the fence that opened above it.
This is the half a whole-buffer test cannot see.  `limit' is the font-lock
REGION, not the buffer, and the region-extending hook stops at paragraph
bounds - so a body that crosses a blank line is handed to a matcher with no
opener above it and comes back as ordinary markup.  With `font-lock-ensure' the
region IS the buffer and the bug never fires."
  (let ((src "```\na *b* c\n\nd *e* f\n"))
    (should (carve-test--face-includes
             (carve-test--face-at-in-region src "*e*" "d *e*") 'carve-code-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at-in-region src "*e*" "d *e*") 'carve-bold-face))))

(ert-deftest carve-test-unterminated-fence-both-passes-agree ()
  "The font-lock pass and the propertize pass read an unterminated fence alike.
At either indent, both passes treat percent signs as code through EOF."
  (let ((column-zero "```\nx\n\na %% b\n")
        (indented "  ```\nx\n\na %% b\n"))
    ;; Column zero: a block, so the percent run is payload in BOTH passes -
    ;; code face from the matcher, punctuation syntax from the propertize pass.
    (should (carve-test--face-includes
             (carve-test--face-at column-zero "%%") 'carve-code-face))
    (should (equal (carve-test--syntax-at column-zero "%%") (string-to-syntax ".")))
    (should (carve-test--face-includes
             (carve-test--face-at indented "%%") 'carve-code-face))
    (should (equal (carve-test--syntax-at indented "%%") (string-to-syntax ".")))))

(ert-deftest carve-heading-caption-percent-comments ()
  (dolist (prefix '("# a " "> # a " "![alt](x.png)\n^ cap " "> ![alt](x.png)\n> ^ cap "))
    (dolist (body '("`x %% b` c" "``x %% b`` c" "!`x %% b` c" "$`x %% b` c" "`x %% b"))
      (let ((source (concat prefix body "\n\nplain tail")))
        (should-not (carve-test--face-includes
                     (carve-test--face-at source "%%") 'font-lock-comment-face))
        (should-not (carve-test--face-includes
                     (carve-test--face-at source "plain tail") 'font-lock-comment-face))))
    (should (carve-test--face-includes
             (carve-test--face-at (concat prefix "`x` %% hidden") "hidden")
             'font-lock-comment-face))
    ;; A tab before the run does not separate it (carve-js 0.1.11): text.
    (should-not (carve-test--face-includes
                 (carve-test--face-at (concat prefix "`x`\t%% shown") "shown")
                 'font-lock-comment-face))))

(ert-deftest carve-caption-needs-an-earlier-block ()
  (dolist (prefix '("" "\n" "  \n\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (concat prefix "^ cap\n") "^ cap")
                 'carve-markup-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "![alt](x.png)\n^ cap\n" "^ cap")
           'carve-markup-face)))

;;;; Editor audit (2026-10): fill, block context, labels, escapes, perf

(defun carve-test--fill (text pos &optional column)
  "Insert TEXT, run `fill-paragraph' at POS with `fill-column' COLUMN or 70."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (setq fill-column (or column 70))
    (goto-char pos)
    (fill-paragraph)
    (buffer-string)))

(defun carve-test--fill-line (text line)
  "Fill at the start of zero-based LINE of TEXT and return the result."
  (carve-test--fill text (with-temp-buffer
                           (insert text)
                           (goto-char (point-min))
                           (forward-line line)
                           (point))))

(defun carve-test--fill-changes-nothing (text)
  "Check that TEXT stays the same when it is filled at any line."
  (dotimes (line (1- (length (split-string text "\n"))))
    (should (equal (carve-test--fill-line text line) text))))

(ert-deftest carve-test-fill-keeps-blocks-apart ()
  "\\[fill-paragraph] fills prose and keeps every block line where it is."
  (dolist (case '(("- first item\n- second item\n" . 1)
                  ("# Heading\ntext after heading\n" . 12)
                  ("text\n# Heading\n" . 1)
                  ("text\n> quoted\n" . 1)
                  ("> a\n> > nested\n" . 3)
                  (":: term\n: def one\n" . 3)
                  ("|= a |= b |\n| 1 | 2 |\n" . 3)
                  ("text\n```js\nx = 1\ny = 2\n```\n" . 1)
                  ("```js\nx = 1\ny = 2\n```\n" . 8)
                  ("%%%\nhidden one\nhidden two\n%%%\n" . 6)
                  ("text\n%% note\nmore\n" . 1)
                  ("::: note\nbody\n:::\n" . 2)
                  ;; `---' is text in 0.2 (U-044); `***' is the break.
                  ("text\n***\nmore\n" . 1)))
    (should (equal (carve-test--fill (car case) (cdr case)) (car case)))))

(ert-deftest carve-test-fill-joins-prose ()
  "\\[fill-paragraph] still joins a paragraph, a list item, a quote and a container body."
  (should (equal (carve-test--fill "para one\npara two\n" 1) "para one para two\n"))
  (should (equal (carve-test--fill "- item one\n  item two\n- next\n" 3)
                 "- item one item two\n- next\n"))
  (should (equal (carve-test--fill "> quoted one\n> quoted two\n" 3)
                 "> quoted one quoted two\n"))
  (should (equal (carve-test--fill "::: note\nbody one\nbody two\n:::\n" 10)
                 "::: note\nbody one body two\n:::\n"))
  (should (equal (carve-test--fill "{.c}\ntext one\ntext two\n" 7)
                 "{.c}\ntext one text two\n")))

(ert-deftest carve-test-fill-keeps-comment-lines ()
  "A line with an inline comment is neither joined nor wrapped (C2-I-023)."
  (dolist (pos '(1 20))
    (should (equal (carve-test--fill "Hello %% hidden\nworld\n" pos)
                   "Hello %% hidden\nworld\n"))
    (should (equal (carve-test--fill "Hello %% hidden words\nworld\n" pos 16)
                   "Hello %% hidden words\nworld\n")))
  (should (equal (carve-test--fill "a\nb %% c\nd\ne\n" 11) "a\nb %% c\nd e\n"))
  ;; The line stays even where the engine reads the `%%' as code.
  (should (equal (carve-test--fill "a `x %% y` b\nc\n" 1) "a `x %% y` b\nc\n"))
  (should (equal (carve-test--fill "50%% off\nc\n" 1) "50%% off c\n")))

(ert-deftest carve-test-fill-keeps-table-rows ()
  "Row attributes, row comments and continuation rows keep a row a row."
  (dolist (text '("| A | B |{.r}\n| c | d |{.r}\n"
                  "| A | B | {.r}{#i}\n| c | d |\n"
                  "| A | B |{.r} %% note\n| c | d | %% note\n"
                  "- | A | B |{.r}\n  | c | d |{.r}\n"
                  "> | A | B |{.r}\n> | c | d |{.r}\n"
                  "| A | B |\n+ a | b |\n+ more | c |\n"
                  "- | A | B |{.r}\n  + a | b |\n  + c | d |\n"))
    (carve-test--fill-changes-nothing text)))

(ert-deftest carve-test-fill-keeps-code-spans ()
  (should (equal (carve-test--fill "Shell `echo \"a   b\"` done.\n" 1)
                 "Shell `echo \"a   b\"` done.\n"))
  (should (equal (carve-test--fill "Shell `echo \"a   b\"` done.\n" 1 14)
                 "Shell\n`echo \"a   b\"`\ndone.\n"))
  (should (equal (carve-test--fill "one\ntwo ``a `  b`` $`c  d`\n" 1)
                 "one two ``a `  b`` $`c  d`\n"))
  ;; Without a partner the backtick is text, and the blanks squeeze.
  (should (equal (carve-test--fill "one `two   three\n" 1) "one `two three\n")))

(ert-deftest carve-test-fill-in-a-narrowed-buffer-reads-the-whole-one ()
  "Filling fence text in a narrowed buffer keeps it, and the fence scan stays right."
  (with-temp-buffer
    (let ((text "= A\n\n```txt\nfoo\nbar\n```\n\n= B\n"))
      (insert text)
      (carve-mode)
      (goto-char (point-min))
      (search-forward "foo")
      (narrow-to-region (line-beginning-position) (point-max))
      (fill-paragraph)
      (widen)
      (should (equal (buffer-string) text))
      (should (equal (mapcar #'car (carve--imenu-create-index)) '("A" "B"))))))

(ert-deftest carve-test-syntax-pass-stays-inside-a-narrowed-buffer ()
  (with-temp-buffer
    (insert "```txt\nfoo %% code\nbar\n```\n\ntext %% note\n")
    (carve-mode)
    (goto-char (point-min))
    (search-forward "foo")
    (narrow-to-region (line-beginning-position) (point-max))
    (cl-flet ((comment-p (word) (goto-char (point-min))
                         (search-forward word)
                         (nth 4 (syntax-ppss))))
      (should-not (comment-p "code"))
      (should (comment-p "note"))))
  (with-temp-buffer
    (insert "%%%\nfoo %% inner\n%%%\n\n50%% code\n")
    (carve-mode)
    (narrow-to-region 5 (point-max))
    (goto-char (point-min))
    (search-forward "inner")
    (should (nth 4 (syntax-ppss)))
    (search-forward "code")
    (should-not (nth 4 (syntax-ppss)))))

(ert-deftest carve-test-fill-keeps-a-comment-in-a-narrowed-line ()
  (with-temp-buffer
    (insert "Hello %% hidden text\n")
    (carve-mode)
    (setq fill-column 9)
    (narrow-to-region 3 (point-max))
    (goto-char 3)
    (fill-paragraph)
    (widen)
    (should (equal (buffer-string) "Hello %% hidden text\n"))))

(ert-deftest carve-test-fill-keeps-the-text-behind-its-marker ()
  (should (equal (carve-test--fill "-{.one .two} `one two three` four\n" 1 17)
                 "-{.one .two} `one two three`\n             four\n"))
  (should (equal (carve-test--fill "![a](b)\n^ `one two three` four\n" 9 9)
                 "![a](b)\n^ `one two three`\n  four\n"))
  (should (equal (carve-test--fill "-   a something follows\n" 1 12)
                 "- a\n    something\n    follows\n")))

(ert-deftest carve-test-fill-reads-no-markup-of-the-block-above ()
  (dolist (above '("- literal `\n" "= Head `\n" "```\nx\n```\n" "- open [\n"))
    (let ((text (concat above "- Hello `a   b` more\n")))
      (should (equal (carve-test--fill text (- (length text) 3)) text)))))

(ert-deftest carve-test-fill-reads-a-link-that-starts-above ()
  (let ((text "Read [hello\n- world](url \"keep me on one line\") more\n"))
    (should (string-match-p "(url \"keep me on one line\")"
                            (carve-test--fill text 14 20)))))

(ert-deftest carve-test-fill-reads-a-comment-behind-an-escaped-bracket ()
  (carve-test--fill-changes-nothing "\\[foo](xyz \"text %% comment\")\nsecond\n")
  (carve-test--fill-changes-nothing "foo](xyz \"text %% comment\")\nsecond\n"))

(ert-deftest carve-test-fill-in-a-narrowed-buffer-stays-inside-it ()
  (with-temp-buffer
    (insert "one\ntwo\nthree\nfour\n")
    (carve-mode)
    (narrow-to-region 5 15)
    (goto-char 5)
    (fill-paragraph)
    (widen)
    (should (equal (buffer-string) "one\ntwo three\nfour\n"))))

(ert-deftest carve-test-fill-keeps-heading-text-apart ()
  "A heading ends at a line that is not indented past its marker (C2-B-154)."
  (dolist (text '("= Heading\n  details\nbody\n"
                  "  = Head\nbody\n"
                  "  = Head\n   more\n body\n"
                  "- = H\n   more\n  body\n"
                  "> = H\n>   more\n> body\n"))
    (carve-test--fill-changes-nothing text))
  (should (equal (carve-test--fill "= H\n  a\nb\nc\n" 9) "= H\n  a\nb c\n"))
  ;; Below item text the line is no heading.
  (should (equal (carve-test--fill "- item\n  = x\n" 1) "- item = x\n")))

(ert-deftest carve-test-fill-keeps-an-attachment-plus ()
  "A `+' at column 0 below an item or a quote attaches a block (C2-B-240)."
  (dolist (text '("- Hello\n+\nworld\n" "> q\n+\nworld\n" "- a\nlazy\n+\nworld\n"
                  "1. a\n+\n%% c\nworld\n"))
    (dolist (line (number-sequence 0 2))
      (should (equal (carve-test--fill-line text line)
                     (if (equal text "- a\nlazy\n+\nworld\n")
                         (if (< line 2) "- a lazy\n+\nworld\n" text)
                       text)))))
  (should (equal (carve-test--fill "- a\n+\nb\nc\n" 7) "- a\n+\nb c\n"))
  ;; Anywhere else it is text.
  (should (equal (carve-test--fill "para\n+\nworld\n" 1) "para + world\n"))
  (should (equal (carve-test--fill ":: t\n: d\n+\nworld\n" 6) ":: t\n: d + world\n")))

(ert-deftest carve-test-fill-keeps-hard-breaks ()
  "A backslash at a line end keeps its line break (C2-I-102)."
  (dolist (text '("Hello\\\nworld\n" "- Hello\\\n  world\n" "> Hello\\\n> world\n"))
    (carve-test--fill-changes-nothing text))
  (should (equal (carve-test--fill "a\nb\\\nc\nd\n" 1) "a b\\\nc\nd\n"))
  (should (equal (carve-test--fill "a\nb\\\nc\nd\n" 6) "a\nb\\\nc d\n"))
  (should (equal (carve-test--fill "Hello\\\\\nworld\n" 1) "Hello\\\\ world\n"))
  ;; `\ ' is a no-break space, and a wrap there would make it a hard break.
  (should (equal (carve-test--fill "one two\\ six\n" 1 9) "one\ntwo\\ six\n"))
  ;; The text above the break still wraps below its marker.
  (should (equal (carve-test--fill ":: t\n: one two\\\n  six\n" 6 9)
                 ":: t\n: one\n  two\\\n  six\n")))

(ert-deftest carve-test-fill-keeps-line-blocks-and-hard-break-blocks ()
  (dolist (text '("::: |\nOne\nTwo\n:::\n" "::: \\\nOne\nTwo\n:::\n"
                  "::: \\\n- a\n  b\n:::\n" "> ::: \\\n> a\n> b\n> :::\n"
                  "- ::: |\n  a\n  b\n  :::\n"
                  ":::: \\\n::: note\nx\ny\n:::\n::::\n"))
    (carve-test--fill-changes-nothing text))
  (should (equal (carve-test--fill "::: \\\na\n:::\nb\nc\n" 13) "::: \\\na\n:::\nb c\n")))

(ert-deftest carve-test-fill-keeps-link-tails-and-attributes-on-a-line ()
  "Only the text of a link may wrap (C2-I-069)."
  (should (equal (carve-test--fill
                  "An [important link](here \"A long title here\").\n" 1 20)
                 "An [important\nlink](here \"A long title here\").\n"))
  (should (equal (carve-test--fill "Some [text]{.one .two} here\n" 1 16)
                 "Some\n[text]{.one .two}\nhere\n"))
  ;; A marker is never left alone on its line.
  (should (equal (carve-test--fill "- `one two three` four\n" 1 12)
                 "- `one two three`\n  four\n")))

(ert-deftest carve-test-fill-undoes-in-one-step ()
  (with-temp-buffer
    (let ((text "one `a  b`\ntwo\n"))
      (insert text)
      (carve-mode)
      (setq fill-column 70)
      (buffer-enable-undo)
      (goto-char (point-min))
      (fill-paragraph)
      (should (equal (buffer-string) "one `a  b` two\n"))
      (primitive-undo 1 buffer-undo-list)
      (should (equal (buffer-string) text)))))

(defun carve-test--fill-region (text &optional from to column)
  "Fill TEXT from FROM to TO with `fill-region' and `fill-column' COLUMN or 40."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (setq fill-column (or column 40))
    (fill-region (or from (point-min)) (or to (point-max)))
    (buffer-string)))

(ert-deftest carve-test-fill-makes-no-block-from-text ()
  (pcase-dolist (`(,column ,text ,filled)
                 '((8 "one two | x | something\n" "one\ntwo |\nx |\nsomething\n")
                   (8 "one two ::: note\n" "one\ntwo :::\nnote\n")
                   (40 "***\n=\nmore\ntext\n" "***\n=\nmore text\n")
                   (40 "::: note\n-\nmore\ntext\n:::\n" "::: note\n-\nmore text\n:::\n")
                   (9 "|aaaaaaaa | b c\n" "|aaaaaaaa | b\nc\n")
                   (14 "a\n1. ***\n> two three four five\n" nil)
                   (12 "one\n> = Heading\n> two three four five\n" nil)))
    (should (equal (carve-test--fill-region text nil nil column) (or filled text)))))

(ert-deftest carve-test-fill-keeps-a-line-inside-a-code-span ()
  (let ((text "one `two\n- three four five six seven eight\n- nine` ten\n"))
    (with-temp-buffer
      (insert text)
      (carve-mode)
      (setq fill-column 20)
      (goto-char (point-min))
      (forward-line 1)
      (fill-paragraph)
      (should (equal (buffer-string) text)))))

(ert-deftest carve-test-fill-region-keeps-the-contract-of-fill-region ()
  (with-temp-buffer
    (insert "one   two\nthree\n")
    (carve-mode)
    (fill-region 3 3)
    (should (equal (buffer-string) "one   two\nthree\n"))
    (fill-region (point-min) (point-max) nil t)
    (should (equal (buffer-string) "one   two three\n"))
    (erase-buffer)
    (insert "  one\n  two\n")
    (should (equal (fill-region (point-min) (point-max)) "  "))
    (erase-buffer)
    (insert "one\n\n> two\n> three\n")
    (should (equal (fill-region (point-min) (point-max)) "> "))))

(ert-deftest carve-test-fill-region-keeps-hard-breaks ()
  (let ((text "a hard break\\\nnext line that has to stay below the break in the output\n")
        (filled "a hard break\\\nnext line that has to stay below the\nbreak in the output\n"))
    (should (equal (carve-test--fill-region text) filled))
    (with-temp-buffer
      (insert text)
      (carve-mode)
      (setq fill-column 40)
      (let ((transient-mark-mode t))
        (push-mark (point-min) t t)
        (fill-paragraph nil t))
      (should (equal (buffer-string) filled)))))

(ert-deftest carve-test-fill-region-fills-each-paragraph-by-its-rules ()
  (should (equal (carve-test--fill-region
                  (concat "= A heading that is longer than the fill column\n"
                          "one\ntwo `a   b`\n\n"
                          "- item\n  more\n- next\n\n"
                          "> quoted\n> text\n\n"
                          "| A | B |{.r}\n| c | d |{.r}\n\n"
                          "x %% note\ny\n\n"
                          "::: |\nOne\nTwo\n:::\n\n"
                          "a\nb\\\nc\nd\n"))
                 (concat "= A heading that is longer than the fill column\n"
                         "one two `a   b`\n\n"
                         "- item more\n- next\n\n"
                         "> quoted text\n\n"
                         "| A | B |{.r}\n| c | d |{.r}\n\n"
                         "x %% note\ny\n\n"
                         "::: |\nOne\nTwo\n:::\n\n"
                         "a b\\\nc d\n"))))

(ert-deftest carve-test-fill-region-stays-on-its-lines ()
  (let ((text "a\nb\nc\nd\n\ne\nf"))
    (should (equal (carve-test--fill-region text 3 7) "a\nb c\nd\n\ne\nf"))
    ;; A line that is selected in part is filled whole.
    (should (equal (carve-test--fill-region text 3 6) "a\nb c\nd\n\ne\nf"))
    (should (equal (carve-test--fill-region text) "a b c d\n\ne f"))
    (should (equal (carve-test--fill-region text 3 3) text))
    (should (equal (carve-test--fill-region "" 1 1) ""))
    (with-temp-buffer
      (insert text)
      (carve-mode)
      (fill-region 1 3 nil nil t)
      (should (equal (buffer-string) "a b c d\n\ne\nf")))))

(ert-deftest carve-test-fill-reads-no-comment-in-a-code-span ()
  (let ((text "Provides syntax, a `%%` comment\nsyntax, an imenu index\n")
        (filled "Provides syntax, a `%%`\ncomment syntax, an imenu\nindex\n"))
    (should (equal (carve-test--fill-region text nil nil 25) filled))
    (dolist (pos '(1 20 22 28 40))
      (should (equal (carve-test--fill text pos 25) filled)))
    (should (equal (carve-test--auto-fill "Provides a `%%` comment syntax\n")
                   "Provides a `%%`\ncomment syntax\n"))))

(ert-deftest carve-test-fill-region-with-hard-newlines ()
  (with-temp-buffer
    (insert "one\ntwo\n")
    (carve-mode)
    (setq-local use-hard-newlines t)
    (fill-region (point-min) (point-max))
    (should (equal (buffer-string) "one two\n"))))

(ert-deftest carve-test-fill-region-of-another-mode-is-left-alone ()
  (with-temp-buffer (carve-mode))
  (with-temp-buffer
    (insert "a\\\nb\n")
    (text-mode)
    (fill-region (point-min) (point-max))
    (should (equal (buffer-string) "a\\ b\n"))))

(ert-deftest carve-test-fill-keeps-quoted-paragraphs-apart ()
  "An empty quote line separates paragraphs, and ends a heading."
  (dolist (case '(("> x\n>\n> a\n> b\n" . "> x\n>\n> a b\n")
                  ("> x\n> \n> a\n> b\n" . "> x\n> \n> a b\n")
                  ("> = H\n>\n>   a\n>   b\n" . "> = H\n>\n>   a b\n")))
    (should (equal (carve-test--fill-line (car case) 2) (cdr case)))
    (should (equal (carve-test--fill-line (car case) 3) (cdr case)))
    (should (equal (car case) (carve-test--fill-line (car case) 1)))))

(defun carve-test--auto-fill (text &optional column)
  "Type TEXT with Auto Fill mode on and `fill-column' COLUMN or 20."
  (with-temp-buffer
    (carve-mode)
    (setq fill-column (or column 20))
    (auto-fill-mode 1)
    (dolist (char (append text nil))
      (let ((last-command-event char)
            (post-self-insert-hook nil))
        (self-insert-command 1)))
    (buffer-string)))

(ert-deftest carve-test-auto-fill-breaks-prose ()
  (should (equal (carve-test--auto-fill "one two three four five six\n")
                 "one two three four\nfive six\n"))
  (should (equal (carve-test--auto-fill "- one two three four five \n")
                 "- one two three four\n  five \n"))
  (should (equal (carve-test--auto-fill "> one two three four five \n")
                 "> one two three four\n> five \n")))

(ert-deftest carve-test-auto-fill-keeps-lines-that-must-stay-whole ()
  (dolist (text '("= A heading that is quite long \n"
                  "| a cell | that is still typed | here |\n"
                  "text %% a comment that is quite long \n"
                  ":: a term that is longer than the column \n"
                  "```\ncode that is longer than the column \n```\n"
                  "::: |\na verse that is longer than the column \n"))
    (should (equal (carve-test--auto-fill text) text))))

(ert-deftest carve-test-auto-fill-keeps-the-blanks-of-markup ()
  (should (equal (carve-test--auto-fill "see [a](u \"some long title here\") and\n")
                 "see\n[a](u \"some long title here\")\nand\n"))
  (should (equal (carve-test--auto-fill "some `code   with  blanks` and more\n")
                 "some\n`code   with  blanks`\nand more\n"))
  ;; `\ ' is a no-break space, and a break there would make it a hard break.
  (should (equal (carve-test--auto-fill "one two three four\\ x five\n")
                 "one two three\nfour\\ x five\n"))
  ;; A pipe at the start of a line may become a table row.
  (should (equal (carve-test--auto-fill "one two three fours | a |\n")
                 "one two three\nfours | a |\n")))

(ert-deftest carve-test-unloading-takes-the-fill-advice-back ()
  (with-temp-buffer (carve-mode))
  (should (advice-member-p #'carve--fill-region 'fill-region))
  (unwind-protect
      (progn (carve-mode-unload-function)
             (should-not (advice-member-p #'carve--fill-region 'fill-region)))
    (with-temp-buffer (carve-mode))))

(ert-deftest carve-test-fill-reads-a-span-over-lines-that-look-like-blocks ()
  "A marker line inside a paragraph is text, and a code span runs on over it."
  (let ((text "one `two\n- three   four` five\n"))
    (should (equal (carve-test--fill-line text 0) text))
    (should (equal (carve-test--fill-line text 1) text)))
  (let ((text "one `two   x\n- three` four\n"))
    (should (equal (carve-test--fill-line text 0) text)))
  (let ((text "> one `two\n> - three   four` five\n"))
    (should (equal (carve-test--fill-line text 1) text)))
  ;; After an item the marker opens the next item, and the backtick is text.
  (should (equal (carve-test--fill-line "- one `two\n- three   four` five\n" 1)
                 "- one `two\n- three four` five\n")))

(ert-deftest carve-test-fill-keeps-lazy-lines-of-hard-blocks ()
  (dolist (text '("- ::: \\\n  one\ntwo\nthree\n  :::\n"
                  "- ::: |\n  one\ntwo\nthree\n  :::\n"))
    (carve-test--fill-changes-nothing text)
    (should (equal (carve-test--fill-region text) text)))
  ;; The next item has left the block.
  (should (equal (carve-test--fill-line "- ::: \\\n  one\n- two\n  three\n" 2)
                 "- ::: \\\n  one\n- two three\n")))

(ert-deftest carve-test-fill-keeps-a-title-in-wide-characters ()
  (let ((link "[漢字](u \"中文標題很長中文標題很長中文標題很長\")"))
    (should (equal (carve-test--fill (concat "one two " link " three\n") 1 20)
                   (concat "one two [漢字\n"
                           (substring link 3) "\nthree\n")))
    (should (equal (carve-test--auto-fill (concat "one two " link " three\n"))
                   (concat "one two [漢字\n"
                           (substring link 3) "\nthree\n")))))

(ert-deftest carve-test-fill-leaves-no-block-marker-alone ()
  "Alone on its line `{.c}' or `***' is a block, and a joined marker opens one."
  (should (equal (carve-test--fill "- {.c} one two three\n" 1 12)
                 "- {.c} one\n  two three\n"))
  (should (equal (carve-test--fill "- one two *** `three  four  five`\n" 1 12)
                 "- one two\n  *** `three  four  five`\n"))
  (should (equal (carve-test--fill "- a)\n  one\n  two\n" 1)
                 "- a)\n  one\n  two\n"))
  (should (equal (carve-test--fill "- a)\n  one\n  two\n" 8)
                 "- a)\n  one two\n"))
  (should (equal (carve-test--fill "=\none\n" 1) "=\none\n")))

(ert-deftest carve-test-fill-keeps-a-quote-marker-that-is-text ()
  (let ((text "one\n> two three four five\n"))
    (should (equal (carve-test--fill text 6 12) text))
    (should (equal (carve-test--fill-region text nil nil 12) text)))
  (should (equal (carve-test--fill "- one\n\n> two three\n> four\n" 10)
                 "- one\n\n> two three four\n")))

(ert-deftest carve-test-fill-wraps-list-item-under-its-text ()
  (should (equal (carve-test--fill
                  (concat "- " (mapconcat #'identity (make-list 20 "word") " ") "\n") 1)
                 (concat "- " (mapconcat #'identity (make-list 13 "word") " ")
                         "\n  " (mapconcat #'identity (make-list 7 "word") " ") "\n"))))

(ert-deftest carve-test-marker-after-paragraph-is-text ()
  (dolist (text '("para\n- not a list\n" "para\n1. not a list\n" "para\nwrapped\nb) not a list\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at text (if (string-match-p "b)" text) "b)"
                                             (if (string-match-p "1\\." text) "1." "- ")))
                 'carve-list-marker-face))))

(ert-deftest carve-test-marker-opens-item-after-a-list-or-blank ()
  (should (carve-test--face-includes
           (carve-test--face-at "- a\nlazy\n- b\n" "- b") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "para\n\n- a\n" "- a") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "# H\n- a\n" "- a") 'carve-list-marker-face))
  ;; However long the item text is.
  (should (carve-test--face-includes
           (carve-test--face-at
            (concat "- a\n" (mapconcat #'identity (make-list 210 "lazy") "\n")
                    "\n- second\n")
            "- second")
           'carve-list-marker-face)))

(ert-deftest carve-test-caption-needs-a-host-block ()
  (should-not (carve-test--face-includes
               (carve-test--face-at "# H\n^ literal\n" "^") 'carve-markup-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "para\n^ literal\n" "^") 'carve-markup-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "para\n\n^ literal\n" "^") 'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "| t |\n^ cap\n" "^") 'carve-markup-face))
  ;; After a blank line it is prose in 0.2 (U-063).
  (should-not (carve-test--face-includes
               (carve-test--face-at "| t |\n\n^ cap\n" "^") 'carve-markup-face)))

(ert-deftest carve-test-blocks-inside-quotes ()
  (should (carve-test--face-includes
           (carve-test--face-at "> # Quoted\n" "Quoted") 'carve-heading-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> - item\n" "- ") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> - a\n> lazy\n> - b\n" "- b") 'carve-list-marker-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "> para\n> - not a list\n" "- not") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> :: term\n" "::") 'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> | x |\n" "|") 'carve-table-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> ::: note\n" ":::") 'carve-admonition-face)))

(ert-deftest carve-test-pipes-only-on-table-rows ()
  (should-not (carve-test--face-includes
               (carve-test--face-at "a | b shell\n" "|") 'carve-table-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "| a | b\n" "|") 'carve-table-face)))

(ert-deftest carve-test-link-stays-on-its-line ()
  ;; A label may wrap inside its paragraph, as carve renders `[a\nb](u)'.
  (should (carve-test--face-includes
           (carve-test--face-at "[a\nb](u)\n" "b") 'carve-link-text-face))
  (should (carve-test--face-includes
           (carve-test--face-at "![a\nb](i.png)\n" "b") 'carve-link-text-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "[a\n\nb](u)\n" "b") 'carve-link-text-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "[a](u\nv)\n" "u") 'carve-url-face)))

(ert-deftest carve-test-percent-in-a-label-hides-the-label ()
  (let ((text "[a %% b](u) z\n"))
    (should (carve-test--face-includes (carve-test--face-at text "b") 'font-lock-comment-face))
    (should (carve-test--face-includes (carve-test--face-at text "a") 'carve-link-text-face))
    (should-not (carve-test--face-includes (carve-test--face-at text "z") 'font-lock-comment-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "::: note [%% hidden]\nx\n:::\n" "hidden")
           'font-lock-comment-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "[a\t%% b](u)\n" "b") 'font-lock-comment-face)))

(ert-deftest carve-test-tab-before-percent-is-text ()
  (should-not (carve-test--face-includes
               (carve-test--face-at "b\t%% shown\n" "shown") 'font-lock-comment-face))
  (should (carve-test--face-includes
           (carve-test--face-at "\t%% hidden\n" "hidden") 'font-lock-comment-face)))

(ert-deftest carve-test-escapes-keep-constructs-closed ()
  (should-not (carve-test--face-includes
               (carve-test--face-at "\\`x` y\n" "x") 'carve-code-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "\\[a](u)\n" "a") 'carve-link-text-face))
  (should (carve-test--face-includes
           (carve-test--face-at "\\\\[a](u)\n" "a") 'carve-link-text-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "\\<https://x.y>\n" "https") 'carve-url-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "\\$`m`\n" "$") 'carve-math-face)))

(ert-deftest carve-test-emphasis-nesting-and-flanking ()
  (should (carve-test--face-includes
           (carve-test--face-at "/it *b* it/\n" "it") 'carve-italic-face))
  (let ((face (carve-test--face-at "/it *b* it/\n" "b")))
    (should (carve-test--face-includes face 'carve-italic-face))
    (should (carve-test--face-includes face 'carve-bold-face)))
  (should-not (carve-test--face-includes
               (carve-test--face-at "x *a*b y\n" "a") 'carve-bold-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a *b\nc* d\n" "c") 'carve-bold-face)))

(ert-deftest carve-test-imenu-and-outline-skip-verbatim ()
  (with-temp-buffer
    (insert "# One\n\n%%%\n# Hidden\n%%%\n\n```\n## Code\n```\n\n####### seven\n\n## Two\n")
    (carve-mode)
    (font-lock-ensure)
    (should (equal (mapcar #'car (carve--imenu-create-index)) '("One" " Two")))
    (when (boundp 'outline-search-function)
      (goto-char (point-min))
      (let (seen)
        (while (outline-next-heading)
          (push (buffer-substring-no-properties (point) (line-end-position)) seen))
        (should (equal (nreverse seen) '("## Two")))))))

(ert-deftest carve-test-syntax-propertize-region-stays-local ()
  "A change below a closed fence re-propertizes from its paragraph, not the top."
  (with-temp-buffer
    (insert "intro\n\n```\na %% b\n\nc\n```\n\npara one\npara two\n")
    (carve-mode)
    (let* ((para (progn (goto-char (point-min)) (search-forward "para two")
                        (match-beginning 0)))
           (inside (progn (goto-char (point-min)) (search-forward "c\n```")
                          (match-beginning 0)))
           (fence (progn (goto-char (point-min)) (search-forward "```")
                         (match-beginning 0))))
      (should (equal (car (carve--syntax-propertize-extend-region para (point-max)))
                     (save-excursion (goto-char para) (forward-line -2) (point))))
      (should (equal (car (carve--syntax-propertize-extend-region inside (point-max)))
                     fence)))))

(ert-deftest carve-test-verbatim-cache-survives-an-edit-below ()
  "An edit after a closed fence does not reread its closer as an opener."
  (with-temp-buffer
    (insert "```\na\n```\n\nzzz\n")
    (carve-mode)
    (should-not (carve--verbatim-region-at (- (point-max) 2)))
    (goto-char (point-max))
    (insert "more text\n")
    (should-not (carve--verbatim-region-at (- (point-max) 2)))
    (should (= 1 (length carve--verbatim-cache)))))


(ert-deftest carve-test-brace-span-alone-on-a-line-is-not-an-attribute-line ()
  "A forced span alone on a line is emphasis, not a block-attribute line.
The face is the ITALIC one, not the generic markup face it used to be: the
braced spellings are now one rule each, so each carries the face of the mark
it means (markup-carve/emacs-carve#19)."
  (with-temp-buffer
    (insert "{/a/b/}")
    (carve-mode)
    (font-lock-ensure)
    (should (eq (get-text-property 2 'face) 'carve-italic-face))))

(ert-deftest carve-test-block-attribute-line-still-highlights ()
  "A real block-attribute line keeps its face."
  (with-temp-buffer
    (insert "{#id .class key=value}")
    (carve-mode)
    (font-lock-ensure)
    (should (eq (get-text-property 2 'face) 'carve-attribute-face))))

(ert-deftest carve-test-language-attribute-inline ()
  "A span's language attribute is an attribute block."
  (should (carve-test--face-includes
           (carve-test--face-at "[x]{:fr} t\n" "{:fr}")
           'carve-attribute-face)))

(ert-deftest carve-test-language-attribute-block-line ()
  "A language attribute alone on a line is a block-attribute line."
  (should (carve-test--face-includes
           (carve-test--face-at "{:fr}\n" "{:fr}")
           'carve-attribute-face)))

(ert-deftest carve-test-language-attribute-with-subtags ()
  "Hyphenated subtags are part of the tag, and other items may follow."
  (should (carve-test--face-includes
           (carve-test--face-at "[y]{:zh-Hant .hl} t\n" "{:zh-Hant")
           'carve-attribute-face)))

(ert-deftest carve-test-empty-language-attribute ()
  "The empty form `{:}' is a valid attribute block."
  (should (carve-test--face-includes
           (carve-test--face-at "[w]{:} t\n" "{:}")
           'carve-attribute-face)))

(ert-deftest carve-test-overlong-language-tag-is-prose ()
  "A run of a language tag has no length limit in 0.2 (C2-I-030).
`[x]{:toolongtag}' sets the language, as carve-js 0.2.3 renders it; the
0.1 limit of eight characters is gone.  A run that is no tag still is
prose: the trailing brace does the anchoring."
  (should (carve-test--face-includes
           (carve-test--face-at "[x]{:toolongtag} t\n" "{:toolongtag}")
           'carve-attribute-face))
  (should (carve-test--face-includes
           (carve-test--face-at "{:toolongtag}\npara\n" "{:toolongtag}")
           'carve-attribute-face))
  (should-not (carve-test--face-at "[x]{:too_long} t\n" "{:too_long}"))
  (should-not (carve-test--face-at "[x]{:toolongtag :too_long} t\n" "{:toolongtag"))
  (should-not (carve-test--face-at "[x]{:toolongtag\t.x} t\n" "{:toolongtag")))

(ert-deftest carve-test-inline-attribute-block-does-not-cross-a-line ()
  "An inline attribute block may not span lines.
Only the standalone attribute LINE continues (markup-carve/carve#897).
Without excluding the newline, an unclosed block ran on through the prose
below it to the next `}\=' anywhere in the buffer.  Both branches of the
rule are checked, because both carried the same payload class."
  (should-not (carve-test--face-at "[x]{:fr item\nprose}\n" "{:fr"))
  (should-not (carve-test--face-at "[x]{.c item\nprose}\n" "{.c"))
  (should-not (carve-test--face-at "[x]{#i item\nprose}\n" "{#i")))

(ert-deftest carve-test-tilde-brace-without-arrow-is-strikethrough ()
  "{~x~} with no ~> arrow is a forced strikethrough, not a substitution.
It now carries the STRIKE face rather than the generic markup face, which is
what this test always said it was."
  (with-temp-buffer
    (insert "x{~gone~}y")
    (carve-mode)
    (font-lock-ensure)
    (should (eq (get-text-property 4 'face) 'carve-strike-face))))

(ert-deftest carve-test-tilde-brace-with-arrow-is-a-strike ()
  "{~old~>new~} is a strike of `old~>new' in 0.2 (U-069)."
  (with-temp-buffer
    (insert "a {~old~>new~} b")
    (carve-mode)
    (font-lock-ensure)
    (should (eq (get-text-property 5 'face) 'carve-strike-face))))

;;; Composite figures (PART 9 §4c, markup-carve/carve#1215).
;;
;; A BARE `::: figure' opener - the fence, its separator, the word `figure',
;; and nothing else - is ONE figure of ordered panels; an opener carrying a
;; quoted title or a `[label]' is not that production and stays the generic
;; container.  The distinction lives entirely in the tail of one line, so the
;; controls below are the point of these tests, not padding: a rule that never
;; reaches them would pass the positive test on its own.

(ert-deftest carve-test-bare-figure-is-a-composite-figure ()
  "A bare `::: figure' opener takes the composite-figure face, not the div one."
  (should (carve-test--face-includes
           (carve-test--face-at "::: figure\n![a](a.png)\n:::\n" ":::")
           'carve-figure-group-face))
  (should (carve-test--face-includes
           (carve-test--face-at "::: figure\n![a](a.png)\n:::\n" "figure")
           'carve-figure-group-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "::: figure\n![a](a.png)\n:::\n" "figure")
               'carve-admonition-face)))

(ert-deftest carve-test-figure-with-title-is-a-generic-container ()
  "`::: figure \"T\"' is not a composite figure; it stays the generic container."
  (let ((src "::: figure \"A titled figure div\"\nbody\n:::\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "figure")
             'carve-admonition-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "figure")
                 'carve-figure-group-face))))

(ert-deftest carve-test-figure-with-label-is-a-generic-container ()
  "`::: figure [g]' is not a composite figure either."
  (let ((src "::: figure [g]\nbody\n:::\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "figure")
             'carve-admonition-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "figure")
                 'carve-figure-group-face))))

(ert-deftest carve-test-tab-separated-figure-is-text ()
  "A tab after the run is no separator, so `:::<TAB>figure' is text.
See C2-B-119, `div_opener' in line-shapes.json, and corpus 254."
  (let ((src ":::\tfigure\nbody\n:::\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "figure")
                 'carve-admonition-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "figure")
                 'carve-figure-group-face))))

(ert-deftest carve-test-figure-trailing-whitespace-is-insignificant ()
  "Trailing whitespace after the kind word does not spoil a bare opener."
  (should (carve-test--face-includes
           (carve-test--face-at "::: figure\t\nbody\n:::\n" "figure")
           'carve-figure-group-face)))

(ert-deftest carve-test-other-container-kinds-are-unchanged ()
  "Only `figure' is reserved; every other kind word keeps the div face."
  (dolist (kind '("note" "warning" "figures" "figure-panel"))
    (let ((src (concat "::: " kind "\nbody\n:::\n")))
      (should (carve-test--face-includes
               (carve-test--face-at src kind)
               'carve-admonition-face))
      (should-not (carve-test--face-includes
                   (carve-test--face-at src kind)
                   'carve-figure-group-face)))))

(ert-deftest carve-test-group-caption-after-the-closer-is-a-caption ()
  "The group caption is an ordinary `^ ' line below the CLOSING fence.
It needs no rule of its own - the caption rule already claims it - and that
claim is an OVER-APPROXIMATION that stays one: a `^ ' line after any other
`:::' closer gets the same face, because no rule in this file has container
state.  Both halves are asserted so the limit is recorded rather than
rediscovered."
  (should (carve-test--face-includes
           (carve-test--face-at "::: figure\n![a](a.png)\n:::\n^ A caption\n" "^ A caption")
           'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "::: note\nbody\n:::\n^ A caption\n" "^ A caption")
           'carve-markup-face)))

;;; The construct ledger (markup-carve/emacs-carve#19).
;;
;; Every test below was written from a MEASUREMENT of what this mode did with
;; the construct, not from the ledger's claim about it: the ledger is the thing
;; under audit.  Each one pins a row that was red - a construct with no rule at
;; all, a construct claimed by a rule about a different construct, or a payload
;; nobody had measured.
;;
;; Where a construct is deliberately NOT fontified, the reason is written in
;; carve-mode.el under "Constructs this mode does not fontify, and why" rather
;; than asserted here: a test that pins the absence of a face would fail the
;; day someone implements it, which is the wrong signal.

(ert-deftest carve-test-local-hard-break-block ()
  "`::: \\' is a recognized `:::' type, and its backslash is part of the opener."
  (should (carve-test--face-includes
           (carve-test--face-at "::: \\\na\nb\n:::\n" "\\")
           'carve-admonition-face))
  ;; ... and inside a container, where the content column is not zero.
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  ::: \\\n  a\n  :::\n" "\\")
           'carve-admonition-face)))

(ert-deftest carve-test-continuation-marker ()
  "A lone `+\' is text in 0.2 (U-014 to U-017), so it is not painted."
  (should-not (carve-test--face-includes
               (carve-test--face-at "- item\n+\nblock\n" "+")
               'carve-markup-face))
  ;; in a block quote, which took the same marker in 0.1
  (should-not (carve-test--face-includes
               (carve-test--face-at "> quoted\n+\n> attached\n" "+")
               'carve-markup-face)))

(defun carve-test--marker-at-line-p (text line)
  "Non-nil when the `+\' on LINE of TEXT has the continuation marker face."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (forward-line (1- line))
    (search-forward "+" (line-end-position))
    (carve-test--face-includes (get-text-property (match-beginning 0) 'face)
                               'carve-markup-face)))

(ert-deftest carve-test-continuation-marker-attaches ()
  "Every shape where 0.1 attached the next block with `+\' is text in 0.2.
These rows were the 0.1 attach cases; U-014 to U-017 make the marker text."
  (pcase-dolist (`(,text ,line)
                 '(("- a\n+\nb\n" 2) ("- a\n  - b\n  +\n  c\n" 3)
                   ("- a\n  - b\n+\npara\n" 3) ("  - a\n  +\n  b\n" 2)
                   ("1. a\n+\nb\n" 2) ("- a\n\n+\nb\n" 3) ("- a\nlazy\n+\nb\n" 3)
                   ("- a\n+\n> q\n" 2) ("- a\n+\n```\nx\n```\n" 2)
                   ("> quoted\n+\n> attached\n" 2) ("> - a\n> +\n> para\n" 2)
                   (":: t\n: a\n+\n- b\n" 3)
                   ("[^a]: x\n+\n- b\n\ny[^a]\n" 2)
                   ("> +\nflush\n" 1) ("> > +\nflush\n" 1)
                   (":: t\nlazy\n: +\nflush\n" 3) ("> outer\n> > +\nflush\n" 2)
                   ("- a\n  > +\npara\n" 2) ("- +\nflush\n" 1) ("- +\n" 1)
                   ("1. +\nflush\n" 1) ("- [ ] +\nflush\n" 1) ("- > +\nflush\n" 1)
                   ("- - +\nflush\n" 1) (":: t\n: +\nflush\n" 2)
                   ("[^a]: +\nflush\n\nx[^a]\n" 1)))
    (should-not (carve-test--marker-at-line-p text line))))

(ert-deftest carve-test-continuation-marker-long-item ()
  "A `+\' after a long item is text in 0.2 too (U-014)."
  (let ((text (concat "- a\n" (apply #'concat (make-list 450 "  more\n"))
                      "+\nnext\n")))
    (should-not (carve-test--marker-at-line-p text 452))))

(ert-deftest carve-test-continuation-marker-refused ()
  "A lone `+\' that attaches nothing is text, like any other character."
  (pcase-dolist (`(,text ,line)
                 '(("- a\n  +\n  b\n" 2) ("- a\n    +\n    b\n" 2)
                   ("- a\n  - b\n  +\npara\n" 3) ("- a\n  - b\n+\n  c\n" 3)
                   ("- a\n+\n- b\n" 2) ("- a\n+\n1. b\n" 2) ("- a\n+\n" 2)
                   ("- a\n+\n\nb\n" 2) ("text\n- a\n+\nb\n" 3) ("para\n+\nx\n" 2)
                   ("para\n\n+\nb\n" 3) ("+\nx\n" 1) ("> a\n> +\n> b\n" 2)
                   ("> +\n> x\n" 1) ("> +\n" 1) ("> +\n\nafter\n" 1)
                   ("> a\n> +\nflush\n" 2) ("> > a\nlazy\n> > +\nz\n" 3)
                   (">   +\n> para\n" 1) ("> - a\n> +\npara\n" 2) ("> +\n- c\n" 1)
                   (":: t\n: a\n+\n" 3) (": +\nflush\n" 1)
                   ("[^a]: +\n- x\n\ny[^a]\n" 1) ("[^a]: +\n  > q\n\nx[^a]\n" 1)
                   ("[^a]: +\n\nsee[^a]\n" 1) (">+\nflush\n" 1) (">>+\nflush\n" 1) ("> >+\nflush\n" 1)
                   (">> +\nflush\n" 1) ("> - a\n>+\n> para\n" 2)
                   (":: t\n: +\n- a\n" 2) (":: t\n: +\n\nx\n" 2)
                   ("```\n+\n```\n" 2)
                   ("- a\n  ```\n  +\n  x\n  ```\n" 3)))
    (should-not (carve-test--marker-at-line-p text line))))

(ert-deftest carve-test-glued-quote-prefix-is-text ()
  "A `>\=' needs a space after it: `>+\=', `>>+\=' and `>> +\=' open no quote.
In `> >+\=' only the first `>\=' is a quote prefix (markup-carve/carve#3421)."
  (dolist (text '(">+\nq\n" ">>+\nq\n" ">> +\nq\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at text ">") 'carve-blockquote-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "> >+\nq\n" ">") 'carve-blockquote-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "> >+\nq\n" ">+") 'carve-blockquote-face)))

(ert-deftest carve-test-list-hosted-quote-continuation ()
  "A first-block `+\' in a quote opened on a list item line is text in 0.2.
The first group held the 0.1 attach cases (markup-carve/carve#3421); U-017
makes every one of them text, like the refused group after it."
  (pcase-dolist (`(,text ,line)
                 '(("- > +\npara\n" 1) ("- > +\n> q\n" 1) ("- > +\n  > q\n" 1)
                   ("- a\n  - > +\n  b\n" 2) ("- a\n  - > +\n# h\n" 2)
                   ("- a\n  - - > +\n  b\n" 2) ("- - > +\n    b\n" 1)
                   ("- > > +\n    b\n" 1) ("- > > +\n> q\n" 1)
                   ("> - > +\n# h\n" 1) ("> - > +\n>   # h\n" 1)
                   ("1. > +\n   b\n" 1) ("- [x] > +\n# h\n" 1)))
    (should-not (carve-test--marker-at-line-p text line)))
  (pcase-dolist (`(,text ,line)
                 '(("- > +\n b\n" 1) ("- a\n  - > +\n b\n" 2) ("- - > +\n  b\n" 1)
                   ("- > > +\n  > q\n" 1) ("- > > +\n  - s\n" 1) ("> - > +\n- s\n" 1)
                   ("> - > +\n>  # h\n" 1) ("- > +\n   # h\n" 1) ("- > +\n" 1)
                   ("- > +\n\n# h\n" 1) ("-  > +\n# h\n" 1)))
    (should-not (carve-test--marker-at-line-p text line))))

(defun carve-test--quote-markers (text)
  "How many quote markers TEXT paints."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-ensure)
    (let ((n 0))
      (goto-char (point-min))
      (while (search-forward ">" nil t)
        (when (carve-test--face-includes
               (get-text-property (match-beginning 0) 'face) 'carve-blockquote-face)
          (setq n (1+ n))))
      n)))

(ert-deftest carve-test-every-quote-marker-in-an-opener-run ()
  "Each quote marker of a line's opener run is painted, after a list marker too.
A marker needs a space or the line end after it, markers are not tab
separated, and a list marker after a paragraph line is text with its quote."
  (pcase-dolist (`(,text ,n)
                 '(("> > q\n" 2) ("- > q\n" 1) ("- > > q\n" 2) ("1. > q\n" 1)
                   ("- [x] > q\n" 1) ("iv. > q\n" 1) (". > q\n" 1) ("a) > q\n" 1) ("> - > q\n" 2) ("para\n- > q\n" 0)
                   ("- >q\n" 0) ("-\t> q\n" 0) ("> >\tq\n" 1) (">> q\n" 0)))
    (should (equal (carve-test--quote-markers text) n))))

(ert-deftest carve-test-continuation-marker-follows-the-next-line ()
  "Emptying the line below a `+\' refontifies the `+\', which then stays text."
  (with-temp-buffer
    (insert "- a\n+\nb\n")
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (forward-line 2)
    (delete-region (point) (line-end-position))
    (font-lock-fontify-region (point) (point-max))
    (goto-char (point-min))
    (search-forward "+")
    (should-not (carve-test--face-includes
                 (get-text-property (match-beginning 0) 'face) 'carve-markup-face))))

(ert-deftest carve-test-description-cache-follows-narrowing ()
  "A cached term verdict does not outlive a narrowing that hides the term."
  (with-temp-buffer
    (insert ":: t\n: a\n: d\n")
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (forward-line 1)
    (narrow-to-region (point) (point-max))
    (forward-line 1)
    (should-not (carve--description-line-p))))

(ert-deftest carve-test-description-needs-a-term ()
  "A `:\' line is a description only below a term; otherwise it is text.
A lazy colon line in a quote stays paragraph text (markup-carve/carve#3493)."
  (dolist (text '(":: t\n: d\n" ":: t\n\n: d\n" ":: t\nlazy\n: d\n"
                  "> :: t\n> : d\n" "- :: t\n  : d\n"))
    (should (carve-test--face-includes
             (carve-test--face-at text ": d") 'carve-markup-face)))
  ;; A term under item or paragraph text is text in 0.2 (U-004, U-009).
  (dolist (text '("- a\n  :: t\n  : d\n" "para\n:: t\n: d\n"
                  ": d\n" ": a\n: d\n" "::  \n: d\n" "para\n: d\n" "- a\n: d\n" ":: t\n\nfoo\n: d\n"
                  "> a\n: d\n" "> q\n> : d\n" "> :: t\n: d\n" "> - :: t\n> : d\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at text ": d") 'carve-markup-face)))
  (should-not (carve-test--face-includes
               (carve-test--face-at "> :  d\n   :  b\n" ":  b") 'carve-markup-face)))

(ert-deftest carve-test-table-continuation-row ()
  "`+ cell | \' merges into the cell above, so its marker is table punctuation.
It used to take the list-marker face, from a bullet rule that wrongly counted
`+\' as a bullet."
  (should (carve-test--face-includes
           (carve-test--face-at "| a | b |\n| x | y |\n+ more | z |\n" "+")
           'carve-table-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "| a | b |\n| x | y |\n+ more | z |\n" "+")
               'carve-list-marker-face)))

(ert-deftest carve-test-plus-is-not-a-bullet ()
  "`+ x\' and `+ [ ] x\' are PARAGRAPHS, so neither takes a marker face.
Both rendered as prose in the engine while this mode painted them as list
markers, which is what put the table row\'s marker in the list palette too."
  (should-not (carve-test--face-at "+ x\n" "+"))
  (should-not (carve-test--face-at "+ [ ] x\n" "+"))
  ;; the real bullets are unaffected
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n" "-") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "* item\n" "*") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "- [x] done\n" "-") 'carve-list-marker-face)))

(ert-deftest carve-test-fenced-block-quote ()
  "`::: >\' is the quote the `>\'-prefixed form builds, not a container.
The sigil is outside the generic rule\'s kind-word class, so that class
matched the empty string before it and an admonition claimed the fence."
  (should (carve-test--face-includes
           (carve-test--face-at "::: >\na\n:::\n" ">")
           'carve-blockquote-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "::: >\na\n:::\n" ">")
               'carve-admonition-face))
  ;; ... and inside a container, where the content column is not zero.
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  ::: >\n  a\n  :::\n" ">")
           'carve-blockquote-face)))

(ert-deftest carve-test-line-block-pipe-is-not-a-table ()
  "An indented `::: |' is a verse container, not a one-column table.
The table rule matched the pipe of an INDENTED line block, so a container
opener came back scoped as a cell delimiter."
  (let ((src "- item\n\n  ::: |\n  a\n  :::\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "|")
             'carve-admonition-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "|")
                 'carve-table-face))))

(ert-deftest carve-test-raw-block-format-token ()
  "A raw fence's `=FORMAT' token is an attribute; a code fence has none."
  (should (carve-test--face-includes
           (carve-test--face-at "```=html\n<b>x</b>\n```\n" "=html")
           'carve-attribute-face))
  (should (carve-test--face-includes
           (carve-test--face-at "``` python\nx = 1\n```\n" "python")
           'carve-code-face)))

(ert-deftest carve-test-fence-shaped-line-in-a-payload-is-not-a-raw-opener ()
  "The format token cannot fire inside another block's verbatim body.
This is why it is a group of the fence matcher rather than a rule of its own:
a rule matching the same shape would paint the `=html' on this line, which is
payload rather than an opener."
  ;; A wider backtick fence holds it; `~~~' is no fence in 0.2 (U-116).
  (should (carve-test--face-includes
           (carve-test--face-at "````\n```=html\n````\n" "=html")
           'carve-code-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "````\n```=html\n````\n" "=html")
               'carve-attribute-face)))

(ert-deftest carve-test-indented-fence-is-a-fence ()
  "A fence at a container's content column is a fence, not two backticks.
The opener was anchored at column zero, so an indented fence fell through to
the INLINE code-span rule: it took the third backtick as a span opener and ran
across the body, leaving two backticks as prose."
  (let ((src "- item\n\n  ```\n  a\n  ```\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "```") 'carve-code-face))
    (should (carve-test--face-includes
             (carve-test--face-at src "  a") 'carve-code-face))))

(ert-deftest carve-test-comment-block-payload-is-inert ()
  "The body of a `%%%' fence is a comment, not Carve.
The syntax table made each FENCE line a comment and left the lines between
them ordinary text, so an emphasis run inside a block that renders nothing
came back bold - the buffer claimed something the document does not say."
  (should (carve-test--face-includes
           (carve-test--face-at "%%%\na *b* c\n%%%\n" "*b*")
           'font-lock-comment-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "%%%\na *b* c\n%%%\n" "*b*")
               'carve-bold-face)))

(ert-deftest carve-test-unclosed-comment-fence-reaches-buffer-end ()
  "A document-level comment block continues across blank lines to EOF."
  (should (carve-test--face-includes
           (carve-test--face-at "%%%\nbody\n\nafter *b*\n" "*b*")
           'font-lock-comment-face)))

(ert-deftest carve-test-abbreviation-definition ()
  "`*[TERM]: expansion' is a definition line at column 0 (C2-B-081)."
  (should (carve-test--face-includes
           (carve-test--face-at "*[HTML]: HyperText Markup Language\n" "*[HTML]:")
           'carve-markup-face))
  (should-not (carve-test--face-at "- item\n\n  *[HTML]: HyperText\n" "*[HTML]:")))

(ert-deftest carve-test-abbreviation-term-is-one-alphanumeric-word ()
  "A term holding punctuation or a space is not a definition (grammar PART 5)."
  (should-not (carve-test--face-at "*[e.g.]: for example\n" "*[e.g.]"))
  (should-not (carve-test--face-at "*[HTTP API]: an interface\n" "*[HTTP API]")))

(ert-deftest carve-test-definitions-at-a-content-column ()
  "A definition stands at column 0 outside every container (C2-B-081)."
  (dolist (definition '("[ref]: https://e.com" "[^a]: note" "*[HTML]: Text"
                        "{$ver}: 1.2"))
    (dolist (form '("- item\n\n  %s\n" "::: note\n%s\n:::\n" " %s\n" "> a\n%s\n"))
      (let ((text (format form definition)))
        (ert-info (text)
          (should-not (carve-test--face-at text (substring definition 0 4))))))
    (should (carve-test--face-at (concat definition "\n")
                                 (substring definition 0 4))))
  (should (equal (carve-test--text-with-face "[^a]: x\n\n- b\n\n  [^a]: c\n"
                                             'carve-footnote-face)
                 "[^a]:")))

(ert-deftest carve-test-reference-image-is-an-image ()
  "`![alt][ref]' is a reference IMAGE, `!' included.
It was claimed by the reference LINK rule, which starts one character to the
right, so the `!' was left as prose and the run read as a link."
  (should (carve-test--face-includes
           (carve-test--face-at "see ![alt][ref] here\n" "![")
           'carve-markup-face))
  ;; The collapsed spelling is the same rule with an empty label.
  (should (carve-test--face-includes
           (carve-test--face-at "see ![ref][] here\n" "![")
           'carve-markup-face)))

(ert-deftest carve-test-escaped-char ()
  "A backslash before ASCII punctuation is markup, and the pair is literal."
  (should (carve-test--face-includes
           (carve-test--face-at "a \\*not bold\\* b\n" "\\*")
           'carve-markup-face)))

(ert-deftest carve-test-escaped-delimiter-cannot-open-emphasis ()
  "An escaped `*' does not open a bold run.
Claiming the pair is what enforces it: font-lock does not override a face an
earlier keyword set, so the delimiter can no longer start a run."
  (should-not (carve-test--face-includes
               (carve-test--face-at "a \\*x* b\n" "x")
               'carve-bold-face)))

(ert-deftest carve-test-escape-inside-a-code-span-is-content ()
  "Inside a code span a backslash is payload, so the code rule keeps it."
  (should (carve-test--face-includes
           (carve-test--face-at "a `x \\* y` z\n" "\\*")
           'carve-code-face)))

(ert-deftest carve-test-hard-break ()
  "A trailing backslash is the one inline mark that renders to nothing."
  (should (carve-test--face-includes
           (carve-test--face-at "line one\\\nline two\n" "\\")
           'carve-markup-face)))

(ert-deftest carve-test-bold-italic ()
  "`/*x*/' is one construct with two marks, not a plain italic."
  (should (carve-test--face-includes
           (carve-test--face-at "a /*both*/ b\n" "/*both*/")
           'carve-bold-italic-face)))

(ert-deftest carve-test-forced-spellings-carry-their-own-mark ()
  "Each braced spelling takes the face of the mark it means.
One rule keyed on a back-reference could not tell which delimiter it had
matched, so a forced bold read the same as a forced strikethrough."
  (dolist (case '(("a{*x*}b" . carve-bold-face)
                  ("a{/x/}b" . carve-italic-face)
                  ("a{_x_}b" . carve-underline-face)
                  ("a{~x~}b" . carve-strike-face)
                  ("a{=x=}b" . carve-highlight-face)
                  ("a{^x^}b" . carve-markup-face)
                  ("a{,x,}b" . carve-markup-face)))
    (should (carve-test--face-includes
             (carve-test--face-at (car case) (substring (car case) 1 6))
             (cdr case)))))

(ert-deftest carve-test-empty-brace-pair-is-text ()
  "An empty brace pair renders literally (markup-carve/carve#1447).
`{--}' is the one exception and is tested with the dashes below."
  (dolist (pair '("{++}" "{##}" "{^^}" "{**}"))
    (should-not (carve-test--face-at (concat "a " pair " b\n") pair))))

(ert-deftest carve-test-editorial-markup-still-highlights ()
  "Requiring content did not cost the four editorial spellings their face."
  ;; `{~old~>new~}' is a strike in 0.2 (U-069), see below.
  (dolist (span '("{+ins+}" "{-del-}" "{# note #}"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat "a " span " b\n") span)
             'carve-critic-face))))

(ert-deftest carve-test-extension-inline ()
  "`:name[content]' is an inline extension; a digit-first name is prose."
  (should (carve-test--face-includes
           (carve-test--face-at "a :kbd[Ctrl] b\n" ":kbd[")
           'carve-markup-face))
  (should-not (carve-test--face-at "a :1[x] b\n" ":1[")))

(ert-deftest carve-test-smart-typography ()
  "Every run the renderer replaces carries the typographic face."
  (dolist (run '("---" "--" "..." "-->" "<--" "<-->" "--->" "<---"
                 "<--->" "<==" "==>" "<==>" "===>" "<===" "<===>"
                 "!=" "<=" ">=" "(tm)" "+-" "{--}"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat "a " run " b\n") run)
             'carve-typographic-face))))

(ert-deftest carve-test-retired-replacements-are-text ()
  "`(c)', `(r)' (carve#4808) and the single-hyphen arrows (carve#4815) are text."
  (dolist (run '("(c)" "(r)" "->" "<-" "<->" "<=>" "---->"
                 "<====" "!==" ">>="))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (concat "a " run " b\n") run)
                 'carve-typographic-face))))

(ert-deftest carve-test-arrow-needs-its-exact-run ()
  "Three-hyphen arrows are complete; four-hyphen shafts stay text."
  (should (equal (carve-test--text-with-face "a--->b\n" 'carve-typographic-face)
                 "--->"))
  (should (equal (carve-test--text-with-face "a<---b\n" 'carve-typographic-face)
                 "<---"))
  (should (equal (carve-test--text-with-face "a---->b\n" 'carve-typographic-face)
                 ""))
  (should (equal (carve-test--text-with-face "a <--> b --> c <-- d\n"
                                             'carve-typographic-face)
                 "<-->--><--")))

(ert-deftest carve-test-comparisons-adjacent-to-hyphens ()
  "Hyphens do not disqualify an exact comparison sign."
  (should (equal (carve-test--text-with-face "a -<= b >=- c ->= d\n"
                                             'carve-typographic-face)
                 "<=>=>=")))

(ert-deftest carve-test-adjacent-arrows-and-escaped-angle ()
  "Adjacent arrows color separately; an escaped angle leaves a dash run."
  (should (equal (carve-test--text-with-face "a--><--b\n"
                                             'carve-typographic-face)
                 "--><--"))
  (should (equal (carve-test--text-with-face "a \\<---- b\n"
                                             'carve-typographic-face)
                 "----")))

(ert-deftest carve-test-braced-en-dash-is-not-a-deletion ()
  "`{--}' is an EN DASH, not an empty deletion (markup-carve/carve#1447).
The deletion rule owned the spelling, so a dash came back as editorial
markup - a claim that the author deleted something."
  (should-not (carve-test--face-includes
               (carve-test--face-at "a {--} b\n" "{--}")
               'carve-critic-face)))

(ert-deftest carve-test-hyphen-run-opening-a-word-stays-literal ()
  "A run with whitespace before it and a word after it stays literal.
That is what keeps `git log --oneline' a flag (markup-carve/carve#1443)."
  (should-not (carve-test--face-at "git log --oneline\n" "--oneline"))
  (should-not (carve-test--face-at "run --force-with-lease now\n" "--force"))
  ;; A numeric range is left-flanked by content, so it converts.
  (should (carve-test--face-includes
           (carve-test--face-at "pages 1--10\n" "--")
           'carve-typographic-face))
  ;; So does a trailing run on an interrupted clause.
  (should (carve-test--face-includes
           (carve-test--face-at "wait--- then\n" "---")
           'carve-typographic-face)))

(ert-deftest carve-test-typography-does-not-reach-into-a-payload ()
  "A dash inside a verbatim run is payload, and the earlier rule keeps it.
The typography rules come last for this reason, so each of these is a
regression test on the ORDER as much as on the rule."
  (should (carve-test--face-includes
           (carve-test--face-at "a `x -- y` z\n" "--") 'carve-code-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a $`x -- y` z\n" "--") 'carve-math-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a <https://e.com/a--b> z\n" "--") 'carve-url-face))
  (should (carve-test--face-includes
           (carve-test--face-at "%% a -- b\n" "--") 'font-lock-comment-face))
  ;; ... and a thematic break is a break, not a dash run.  `---' alone on a
  ;; line is an em dash in 0.2 (U-044), so the break is `***'.
  (should (carve-test--face-includes
           (carve-test--face-at "a\n\n***\n\nb\n" "***") 'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a\n\n---\n\nb\n" "---") 'carve-typographic-face)))

(ert-deftest carve-test-verbatim-payloads-are-inert ()
  "No inline rule reaches inside a payload that is not Carve.
One sample per construct with a live emphasis marker in the payload; the
positive half of each pair is what keeps the negative honest, because a
negative alone passes just as well when the search lands somewhere else."
  (dolist (case '(("```\na *b* c\n```\n" . carve-code-face)
                  ("```=html\na *b* c\n```\n" . carve-code-face)
                  ("%%%\na *b* c\n%%%\n" . font-lock-comment-face)
                  ("%% a *b* c\n" . font-lock-comment-face)
                  ("x %% a *b* c\n" . font-lock-comment-face)
                  ("a `x *b* y`{=html} z\n" . carve-code-face)
                  ("a !`x *b* y` z\n" . carve-code-face)
                  ("a `x *b* y` z\n" . carve-code-face)
                  ("a <https://e.com/x*b*y> z\n" . carve-url-face)
                  ("a $`x *b* y` z\n" . carve-math-face)
                  ("a $$`x *b* y` z\n" . carve-math-face)
                  ("a {% x *b* y %} z\n" . font-lock-comment-face)
                  ("a {# x *b* y #} z\n" . carve-critic-face)))
    (should (carve-test--face-includes
             (carve-test--face-at (car case) "*b*") (cdr case)))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (car case) "*b*") 'carve-bold-face))))

(ert-deftest carve-test-heading-at-a-content-column ()
  "A heading opens at its container's content column too."
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  # Head\n" "Head")
           'carve-heading-face))
  ;; ... and a `#' inside a fenced body is still payload.
  (should (carve-test--face-includes
           (carve-test--face-at "```\n# not a heading\n```\n" "# not")
           'carve-code-face)))

(ert-deftest carve-test-inline-footnote-is-not-the-reference-rule ()
  "`^[text]' is a construct of its own, and it had no rule.
The ledger read it as implemented on the strength of the REFERENCE rule -
`[^id]', one construct over - whose regexp cannot match a caret-bracket run at
all.  Both halves are asserted, because the positive alone would pass just as
happily if the reference rule were the one firing."
  (should (carve-test--face-includes
           (carve-test--face-at "a ^[a note] b\n" "^[")
           'carve-footnote-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a ^[a note] b\n" "a note")
           'carve-link-text-face))
  ;; ... and the reference spelling still fires on its own shape.
  (should (carve-test--face-includes
           (carve-test--face-at "a [^id] b\n" "[^id]")
           'carve-footnote-face)))

(ert-deftest carve-test-inline-span-is-not-the-code-span-rule ()
  "`[text]{.c}' is a span, and its brackets had no rule.
The ledger cited the CODE span rule, which matches a backtick run and cannot
match a bracketed one: only the trailing attribute block was painted, by a
different rule again."
  (should (carve-test--face-includes
           (carve-test--face-at "a [x]{.c} b\n" "[")
           'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a [x]{.c} b\n" "x")
           'carve-link-text-face))
  ;; The `{' is what tells a span from a link, so a link is still a link.
  (should (carve-test--face-includes
           (carve-test--face-at "a [t](u) b\n" "u")
           'carve-url-face))
  ;; ... and a citation bracket is not a span.
  (should (carve-test--face-includes
           (carve-test--face-at "see [@key] here\n" "[@key")
           'carve-mention-face)))

;;; A percent run only opens a comment where the language has one
;;; (markup-carve/emacs-carve#22).
;;
;; The syntax table gives `%' the comment-start flags, so `%%' opened a comment
;; to end of line ANYWHERE.  Syntactic fontification runs before the keywords
;; and the keywords are non-override, so no rule below could take the region
;; back - which is why the fix is a `syntax-propertize-function' and why these
;; tests assert the FACE of the payload rather than the presence of a rule.
;;
;; Every shape is asserted twice where a column can change it: at column zero
;; and again at a container's content column, because a construct that only
;; works at column zero is the failure this mode has shipped before.

(ert-deftest carve-test-percent-in-a-code-span-is-not-a-comment ()
  "A code span's payload is verbatim, so a `%%' in it opens nothing."
  (dolist (src '("a `x %% y` z\n" "- item\n\n  a `x %% y` z\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "%%") 'carve-code-face))
    ;; The closing backtick and the tail of the line are outside the span, so
    ;; a comment that swallowed them would show up here.
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "z") 'font-lock-comment-face))))

(ert-deftest carve-test-percent-in-a-verbatim-prefix-run-is-not-a-comment ()
  "The math, literal and raw spellings of a backtick run protect it too.
Each one lost its OWN face as well before this: the comment face was already
on the payload when the keywords ran, so the math rule could not apply."
  (dolist (case '(("a $`x %% y` z\n" . carve-math-face)
                  ("a $$`x %% y` z\n" . carve-math-face)
                  ("a !`x %% y` z\n" . carve-code-face)
                  ("a `<i>%%</i>`{=html} z\n" . carve-code-face)))
    (should (carve-test--face-includes
             (carve-test--face-at (car case) "%%") (cdr case)))))

(ert-deftest carve-test-percent-in-a-fenced-body-is-payload ()
  "A fenced body is verbatim, at column zero and at a content column."
  (dolist (src '("```\na %% b\n```\n" "- item\n\n  ```\n  a %% b\n  ```\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "%%") 'carve-code-face))))

(ert-deftest carve-test-percent-in-a-link-does-not-kill-the-link ()
  "A `%%' in a label or a destination leaves the link a link.
The engine renders `a [x %% y](u) z' as a link followed by `z'; the comment
took the label, the destination, the parentheses and the tail of the line."
  (dolist (src '("a [x %% y](u) z\n" "a ![x %% y](u) z\n" "a [x](u%%v) z\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "u") 'carve-url-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "z") 'font-lock-comment-face)))
  ;; ... and the payload has to CLOSE for the bracket run to be one of those.
  ;; `a [x %% y](u z' is no link, and the engine renders it `a [x' - the
  ;; comment reaching the end of the line after all.
  (dolist (src '("a [x %% y](u z\n" "a [x %% y][r z\n" "a [x %% y]{.c z\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "%% y") 'font-lock-comment-delimiter-face))))

(ert-deftest carve-test-percent-in-an-autolink-is-part-of-the-url ()
  "An autolink's text IS its destination, so a percent-encoded path is URL."
  (should (carve-test--face-includes
           (carve-test--face-at "a <https://e.com/a%%b> z\n" "%%")
           'carve-url-face)))

(ert-deftest carve-test-percent-needs-whitespace-before-it ()
  "`50%%' is literal text: a comment marker is preceded by whitespace.
Spec, \"Comments\": without preceding whitespace `%%' stays literal, which is
what keeps a percentage safe."
  (dolist (src '("a 50%% off\n" "a x%%y z\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "%%") 'font-lock-comment-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "%%") 'font-lock-comment-delimiter-face))))

(ert-deftest carve-test-escaped-percent-is-not-a-comment ()
  "`\\%%' is an escaped percent, so the run cannot open a comment."
  (should-not (carve-test--face-includes
               (carve-test--face-at "a \\%% b\n" "b") 'font-lock-comment-face)))

(ert-deftest carve-test-percent-after-an-unpartnered-run-is-a-comment ()
  "An unpartnered backtick run is text, so a `%%' after it opens a comment."
  (dolist (src '("a `x %% y\n" "a `x\nb %% y\n" "a ``x `c` %% y\n" "| a `b | %% y\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "%% y") 'font-lock-comment-delimiter-face)))
  (should-not (carve-test--face-includes
               (carve-test--face-at "a `x %% y\nb` c\n" "%% y")
               'font-lock-comment-delimiter-face)))

(ert-deftest carve-test-code-span-closer-past-the-syntax-chunk ()
  "The syntax pass reads a code span whose closer lies past the asked position."
  (with-temp-buffer
    (insert "a `x %% y\n" (apply #'concat (make-list 400 "words on a line\n"))
            "end` z\n")
    (carve-mode)
    (goto-char (point-min))
    (should-not (nth 4 (syntax-ppss (line-end-position))))))

(ert-deftest carve-test-a-comment-is-still-a-comment ()
  "The narrowing does not take the comment constructs with it.
A comment line at column zero and at a content column, a trailing comment
after prose, and the two delimiter lines of a comment fence."
  (dolist (src '("%% hidden\n" "- item\n\n  %% hidden\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "hidden") 'font-lock-comment-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "x %% note\n" "note") 'font-lock-comment-face))
  (should (carve-test--face-includes
           (carve-test--face-at "%%%\nbody\n%%%\n" "body") 'font-lock-comment-face)))

;;; The payload axis: a run the engine keeps verbatim keeps its markup inert
;;; (markup-carve/emacs-carve#21).
;;
;; A construct that is recognized but does not hold its payload is worse than
;; one that is not highlighted at all, because the buffer then claims the
;; document says something it does not.  Each test below pins a shape
;; carve-grammars' generated payload sweep found leaking, and each asserts the
;; payload's face rather than the construct's, because the payload is the
;; question.

(ert-deftest carve-test-wide-backtick-run-is-paired-at-its-own-width ()
  "A run of two backticks is closed by a run of two, not by the next one.
The span was paired ONE CHARACTER IN - from the second backtick of the opener
to the third of the closer - so the outer backtick at each end was left
outside it and a payload reaching either seam coloured."
  (dolist (src '("a ``x *b* y`` z\n" "- item\n\n  a ``x *b* y`` z\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "``x") 'carve-code-face))
    (should (carve-test--face-includes
             (carve-test--face-at src "*b*") 'carve-code-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "*b*") 'carve-bold-face)))
  ;; A run of a DIFFERENT width does not close it, so the span holds a literal
  ;; backtick pair: `a ``x `y` z`` w' is one span, not two.
  (should (carve-test--face-includes
           (carve-test--face-at "a ``x `y` z`` w\n" "y") 'carve-code-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "a ``x `y` z`` w\n" "w") 'carve-code-face)))

(ert-deftest carve-test-unpartnered-backtick-run-is-text ()
  "The markup after an unpartnered run is live, and so are shorter runs in it."
  (dolist (src '("a `x *b* y\nc *d* e\n" "a ``x *b* y\nc *d* e\n"
                 "a $`x *b* y\nc *d* e\n" "| `a | *b* |\n| b` | *d* |\n"))
    (dolist (run '("*b*" "*d*"))
      (should (carve-test--face-includes
               (carve-test--face-at src run) 'carve-bold-face)))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "`") 'carve-code-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "a ``x `*b*` y\n" "*b*") 'carve-code-face))
  (should (carve-test--face-includes
           (carve-test--face-at "[a `b](u) c\n" "a `b") 'carve-link-text-face)))

(ert-deftest carve-test-prose-end-is-found-once-per-run ()
  "The search for the end of a run does not start over at each construct."
  (dolist (line '("| `x` | {# a #} |\n" "words `x` and {# a #}\n"))
    (with-temp-buffer
      (insert (apply #'concat (make-list 100 line)))
      (carve-mode)
      (let* ((calls 0)
             (count (lambda (&rest _) (setq calls (1+ calls)))))
        ;; Asked once for each line that the search walks over.
        (advice-add 'carve--metadata-end :before count)
        (unwind-protect (font-lock-ensure)
          (advice-remove 'carve--metadata-end count))
        (should (< calls 1000))))))

(ert-deftest carve-test-delimited-comment-crosses-a-soft-break ()
  "`{% ... %}' delimits a comment inside a PARAGRAPH, not inside a line.
Its own rule said so - \"the whole run takes the comment face and the emphasis
rules below never reach inside\" - and its body was `not-newline'."
  (dolist (src '("a {% x\n*b* %} z\n" "- item\n\n  a {% x\n  *b* %} z\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*b*") 'font-lock-comment-face))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "*b*") 'carve-bold-face)))
  ;; A BLANK LINE still ends it: the engine renders the second half of
  ;; `a {% x' + blank + `*b* %} z' as a paragraph with a bold run in it.
  (should (carve-test--face-includes
           (carve-test--face-at "a {% x\n\n*b* %} z\n" "*b*") 'carve-bold-face)))

(ert-deftest carve-test-editorial-comment-crosses-a-soft-break ()
  "`{# ... #}' is bounded by its paragraph too, for the same reason."
  (should (carve-test--face-includes
           (carve-test--face-at "a {# x\n*b* #} z\n" "*b*") 'carve-critic-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "a {# x\n*b* #} z\n" "*b*") 'carve-bold-face))
  ;; An EMPTY brace pair is still text (markup-carve/carve#1447), which the
  ;; matcher has to keep saying now that the payload may be a newline.
  (should-not (carve-test--face-includes
               (carve-test--face-at "a {##} b\n" "{##}") 'carve-critic-face)))

(ert-deftest carve-test-indented-delimiter-closes-same-container-fence ()
  "A bare matching run closes the fence at any indent in its container."
  (should (carve-test--face-includes
           (carve-test--face-at "````\n  ````\n*b*\n````\n" "*b*") 'carve-bold-face))
  (should (carve-test--face-includes
           (carve-test--face-at "```\n  ```\n*b*\n```\n" "*b*") 'carve-bold-face))
  ;; ... and a fence that opens at a container's content column still closes
  ;; at that column.
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  ```\n  *b*\n  ```\n\n*c*\n" "*b*")
           'carve-code-face))
  (should (carve-test--face-includes
           (carve-test--face-at "- item\n\n  ```\n  *b*\n  ```\n\n*c*\n" "*c*")
           'carve-bold-face))
  ;; The column is a COLUMN, not a spelling of whitespace: an opener indented
  ;; with eight spaces still meets a closer indented with one tab.  0.2 has
  ;; no tilde fence (U-116), so the backtick one answers it.
  (let ((src "        ```\n*b*\n\t```\n\n*c*\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*b*") 'carve-code-face))
    (should (carve-test--face-includes
             (carve-test--face-at src "*c*") 'carve-bold-face)))
  ;; The tilde spelling is text, so its `*b*' is bold.
  (should (carve-test--face-includes
           (carve-test--face-at "        ~~~\n*b*\n\t~~~\n" "*b*") 'carve-bold-face)))

(defun carve-test--face-after-partial-fontify (text from search)
  "Fontify TEXT from FROM's line to its end only, then return SEARCH's face.
`font-lock-ensure' hands the whole buffer to the keywords, which is not what a
real editor does: it fontifies a CHUNK.  A multi-line construct is only
reliable if the mode widens that chunk to the construct's bounds, and this is
the only way to ask."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-set-defaults)
    (goto-char (point-min))
    (search-forward from)
    (font-lock-fontify-region (line-beginning-position) (point-max))
    (goto-char (point-min))
    (search-forward search)
    (goto-char (match-beginning 0))
    (get-text-property (point) 'face)))

(ert-deftest carve-test-a-chunk-is-widened-to-its-paragraph ()
  "A multi-line run keeps its payload when only its SECOND line is fontified.
The three matchers that reach past a line - a backtick run and
the two delimited comments - are handed a chunk of the buffer by font-lock,
and a chunk starting inside a run has no opener to find."
  (should (carve-test--face-includes
           (carve-test--face-after-partial-fontify "a `x *b* y\nc *d*` e\n" "c *d*" "*d*")
           'carve-code-face))
  (should (carve-test--face-includes
           (carve-test--face-after-partial-fontify "a {% x\n*b* %} z\n" "*b*" "*b*")
           'font-lock-comment-face))
  (should (carve-test--face-includes
           (carve-test--face-after-partial-fontify "a {# x\n*b* #} z\n" "*b*" "*b*")
           'carve-critic-face))
  ;; And widening does not hand the prose after a CLOSED block to the block:
  ;; a chunk starting on the line after a closer walks back to the opener, and
  ;; a delimiter run that opens its line is not an inline opener either.
  (should (carve-test--face-includes
           (carve-test--face-after-partial-fontify "```\na\n```\nb *c* d\n" "b *c*" "*c*")
           'carve-bold-face)))

(defconst carve-test--destination-runs
  '(("/" . carve-italic-face) ("*" . carve-bold-face))
  "Each bare delimiter and the face of its run.
Bare `_', `~' and `=' runs are text in 0.2 (U-065 to U-067).")

(defun carve-test--destinations (d)
  "Link destinations and autolinks holding the delimiter D."
  (list (concat "[x](http://a.b/c" d ")")
        (concat "[x](http://a" d "b/c)")
        (concat "<http://a.b/c" d ">")
        (concat "<http://a" d "b>")
        (concat "![x](a.png \"t" d "u\")")
        (concat "![x](a.png 't" d "u')")
        (concat "![x](a.png \"t" d "\")")
        (concat "![x](a.png 't" d "')")
        (concat "[x](foo(bar)" d "baz)")
        (concat "[x](foo\\)x" d "y)")
        (concat "[x](foo(bar(\\x))" d "y)")
        (concat "[x](a(b(c(d)))" d "e)")
        (concat "<" (make-string 40 ?a) ":x" d "y>")))

(ert-deftest carve-test-a-delimiter-in-a-destination-closes-nothing ()
  "A bare delimiter never pairs across a link destination or an autolink.
PART 9 S9 E2a: `/see [x](http://a.b/c/) now/' is one italic run."
  (dolist (run carve-test--destination-runs)
    (dolist (dest (carve-test--destinations (car run)))
      (let ((text (concat (car run) "see " dest " now" (car run) "\n")))
        (ert-info (text :prefix "Input: ")
          (should (carve-test--face-includes
                   (carve-test--face-at text "see") (cdr run)))
          (should (carve-test--face-includes
                   (carve-test--face-at text " now") (cdr run)))))))
  (should (carve-test--face-includes
           (carve-test--face-at "/see [x](http://a.b/c/) now/\n" "http")
           'carve-italic-face))
  (let ((text "/*see [x](a*/b) now*/\n"))
    (ert-info (text :prefix "Input: ")
      (should (carve-test--face-includes
               (carve-test--face-at text " now") 'carve-bold-italic-face)))))

(ert-deftest carve-test-a-delimiter-in-a-destination-opens-nothing ()
  "An opener inside a destination or an autolink pairs with nothing after it."
  (dolist (case '(("[x](/b) c/\n" . " c/")
                  ("x <foo:(/y)> z/\n" . " z/")
                  ("![x](a \"t /u\") c/\n" . " c/")))
    (ert-info ((car case) :prefix "Input: ")
      (should-not (carve-test--face-includes
                   (carve-test--face-at (car case) (cdr case))
                   'carve-italic-face)))))

(ert-deftest carve-test-an-email-autolink-is-opaque ()
  "An underscore inside an email autolink closes nothing.
The bare `_' run is text in 0.2 (U-065), so the braced span carries it."
  (should (carve-test--face-includes
           (carve-test--face-at "{_see <a_b@c_d.de> now_}\n" " now")
           'carve-underline-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "_see <a_b@c_d.de> now_\n" " now")
               'carve-underline-face)))

(ert-deftest carve-test-a-malformed-email-autolink-is-not-opaque ()
  "`<x@a.b/>' is not an email autolink, so its `/' closes the run."
  (should-not (carve-test--face-includes
               (carve-test--face-at "/see <x@a.b/> now/\n" " now")
               'carve-italic-face)))

;;;; Native fontification of fence bodies

(ert-deftest carve-test-native-fence-js-keyword ()
  "A `js' fence body is fontified by the JavaScript mode."
  (let ((carve-fontify-code-blocks-natively t))
    (let ((face (carve-test--face-at "```js\nconst x = 1;\n```\n" "const")))
      (should (carve-test--face-includes face 'font-lock-keyword-face))
      (should (carve-test--face-includes face 'carve-code-face)))))

(ert-deftest carve-test-native-fence-carve-body ()
  "A `carve' fence body gets Carve's own faces."
  (let ((carve-fontify-code-blocks-natively t))
    (should (carve-test--face-includes
             (carve-test--face-at "```carve\na *bold* b\n```\n" "*bold*")
             'carve-bold-face))))

(ert-deftest carve-test-native-fence-carve-in-carve ()
  "A carve fence inside a carve fence stays one code face, and does not recurse."
  (let ((carve-fontify-code-blocks-natively t)
        (src "````carve\n```carve\na *x* b\n```\n*y*\n````\n"))
    (let ((face (carve-test--face-at src "*x*")))
      (should (carve-test--face-includes face 'carve-code-face))
      (should-not (carve-test--face-includes face 'carve-bold-face)))
    (should (carve-test--face-includes (carve-test--face-at src "*y*")
                                       'carve-bold-face))))

(ert-deftest carve-test-native-fence-off ()
  "With native fontification off, a body keeps the single code face."
  (let ((carve-fontify-code-blocks-natively nil))
    (should (eq (carve-test--face-at "```js\nconst x = 1;\n```\n" "const")
                'carve-code-face))))

(ert-deftest carve-test-native-fence-unknown-language ()
  "An info string naming no available mode falls back to the code face."
  (let ((carve-fontify-code-blocks-natively t))
    (should (eq (carve-test--face-at "```nosuchlang\nconst x = 1;\n```\n" "const")
                'carve-code-face))))

(ert-deftest carve-test-native-fence-shorter-inner-fence-stays-open ()
  "A three-backtick line inside a four-backtick fence does not close it."
  (let ((carve-fontify-code-blocks-natively t)
        (src "````python\n```\ndef f(): pass\n````\n\n*after*\n"))
    (should (carve-test--face-includes (carve-test--face-at src "def")
                                       'font-lock-keyword-face))
    (should (carve-test--face-includes (carve-test--face-at src "*after*")
                                       'carve-bold-face))))

(ert-deftest carve-test-native-fence-language-aliases ()
  "Short info strings resolve to their language's mode."
  (should (eq (carve--fence-lang-mode "sh") 'sh-mode))
  (should (eq (carve--fence-lang-mode "bash") 'sh-mode))
  (should (eq (carve--fence-lang-mode "py") 'python-mode))
  (should (eq (carve--fence-lang-mode "crv") 'carve-mode))
  (should (memq (carve--fence-lang-mode "js") '(js-mode js-ts-mode)))
  (should-not (carve--fence-lang-mode "math"))
  (should-not (carve--fence-lang-mode "nosuchlang")))

(ert-deftest carve-test-native-fence-heading-not-in-imenu ()
  "A heading inside a natively fontified carve fence stays out of imenu."
  (let ((carve-fontify-code-blocks-natively t))
    (with-temp-buffer
      (insert "```carve\n# inside\n```\n\n# outside\n")
      (carve-mode)
      (font-lock-ensure)
      (should (equal (mapcar #'car (carve--imenu-create-index)) '("outside"))))))

(ert-deftest carve-test-import-target-is-a-sibling-crv ()
  (should (equal (carve--import-target "/tmp/notes/readme.md")
                 "/tmp/notes/readme.crv"))
  (should (equal (carve--import-target "/tmp/page.v2.html") "/tmp/page.v2.crv")))

(ert-deftest carve-test-import-format-follows-the-extension ()
  (should (equal (carve--import-format "a.md") "markdown"))
  (should (equal (carve--import-format "a.HTM") "html"))
  (should (equal (carve--import-format "a.djot") "djot"))
  (should (equal (carve--import-format "a.bbcode") "bbcode"))
  (should-not (carve--import-format "a.txt"))
  (should-not (carve--import-format "Makefile")))

(defun carve-test--with-stub-cli (script body)
  "Run BODY with `carve-command' bound to a shell stub running SCRIPT.
BODY is called with a fresh temporary directory."
  (let* ((dir (file-name-as-directory (make-temp-file "carve-import" t)))
         (stub (expand-file-name "carve-stub" dir)))
    (unwind-protect
        (progn
          (with-temp-file stub (insert "#!/bin/sh\n" script "\n"))
          (set-file-modes stub #o755)
          (let ((carve-command stub))
            (funcall body dir)))
      (dolist (buf (buffer-list))
        (let ((f (buffer-file-name buf)))
          (when (and f (string-prefix-p dir f))
            (kill-buffer buf))))
      (delete-directory dir t))))

(defun carve-test--preview (text &optional file command)
  "Preview TEXT in a buffer visiting FILE, with COMMAND as local `carve-command'.
Return the contents of the output and diagnostics buffers as (OUT . DIAGNOSTICS)."
  (let ((display-buffer-overriding-action '(display-buffer-no-window)))
    (with-temp-buffer
      (insert text)
      (carve-mode)
      (when command (setq-local carve-command command))
      (setq buffer-file-name file)
      (unwind-protect (carve-preview-buffer)
        (setq buffer-file-name nil))))
  (cl-flet ((contents (name) (with-current-buffer name (buffer-string))))
    (cons (contents "*Carve Output*") (contents "*Carve Diagnostics*"))))

(ert-deftest carve-test-cli-commands-use-the-buffer-local-command ()
  (carve-test--with-stub-cli
   "echo local"
   (lambda (dir)
     (let ((stub carve-command)
           (carve-command (expand-file-name "no-such-carve" dir))
           (src (expand-file-name "doc.md" dir)))
       (should (equal (car (carve-test--preview "x\n" nil stub)) "local\n"))
       (write-region "x\n" nil src)
       (with-temp-buffer
         (setq-local carve-command stub)
         (carve-import-file src))
       (should (equal (with-temp-buffer
                        (insert-file-contents (concat dir "doc.crv"))
                        (buffer-string))
                      "local\n"))))))

(ert-deftest carve-test-preview-passes-the-include-root ()
  (carve-test--with-stub-cli
   "echo \"$#:$1:$2\""
   (lambda (dir)
     (should (equal (car (carve-test--preview "x\n" (concat dir "a.crv")))
                    (format "2:--include-root:%s\n" (directory-file-name dir))))
     (should (equal (car (carve-test--preview "x\n")) "0::\n"))
     (should (equal (car (carve-test--preview "x\n" "/ssh:host:/tmp/a.crv"))
                    "0::\n")))))

(ert-deftest carve-test-preview-keeps-diagnostics-out-of-the-output ()
  (carve-test--with-stub-cli
   "echo '<p>x</p>'; echo 'carve: note' >&2"
   (lambda (_dir)
     (should (equal (carve-test--preview "x\n")
                    '("<p>x</p>\n" . "carve: note\n")))))
  ;; A clean run empties the diagnostics of the one before.
  (carve-test--with-stub-cli
   "echo '<p>y</p>'"
   (lambda (_dir)
     (should (equal (carve-test--preview "y\n") '("<p>y</p>\n" . ""))))))

(ert-deftest carve-test-preview-shows-the-output-of-a-failed-run ()
  (dolist (case '(("echo part; exit 1" . "*Carve Output*")
                  ("echo broken >&2; exit 1" . "*Carve Diagnostics*")))
    (carve-test--with-stub-cli
     (car case)
     (lambda (_dir)
       (let (shown)
         (cl-letf (((symbol-function 'display-buffer)
                    (lambda (buffer &rest _) (push (buffer-name buffer) shown))))
           (should-error (carve-test--preview "x\n") :type 'user-error))
         (should (equal shown (list (cdr case)))))))))

(ert-deftest carve-test-preview-refreshes-read-only-buffers ()
  (dolist (name '("*Carve Output*" "*Carve Diagnostics*"))
    (with-current-buffer (get-buffer-create name) (setq buffer-read-only t)))
  (unwind-protect
      (carve-test--with-stub-cli
       "echo ok; echo note >&2"
       (lambda (_dir)
         (should (equal (carve-test--preview "x\n") '("ok\n" . "note\n")))))
    (dolist (name '("*Carve Output*" "*Carve Diagnostics*"))
      (with-current-buffer name (setq buffer-read-only nil)))))

(ert-deftest carve-test-preview-reports-a-failure ()
  (carve-test--with-stub-cli
   "echo 'carve: broken' >&2; exit 3"
   (lambda (_dir)
     (should (equal (cadr (should-error (carve-test--preview "x\n")
                                        :type 'user-error))
                    "Carve preview failed (exit 3); see *Carve Diagnostics*"))
     (should (equal (with-current-buffer "*Carve Diagnostics*" (buffer-string))
                    "carve: broken\n")))))

(ert-deftest carve-test-sample-images-exist ()
  (let ((dir (file-name-directory (locate-library "carve-mode"))))
    (with-temp-buffer
      (insert-file-contents (expand-file-name "sample.crv" dir))
      (while (re-search-forward "!\\[[^]]*\\](\\([^):]+\\))" nil t)
        (should (file-exists-p (expand-file-name (match-string 1) dir)))))))

(ert-deftest carve-test-import-writes-and-visits-the-sibling ()
  (carve-test--with-stub-cli
   "echo \"$1 $2 $3\"; echo '*bold*'"
   (lambda (dir)
     (let ((src (expand-file-name "doc.md" dir)))
       (write-region "**bold**\n" nil src)
       (should (equal (carve-import-file src) (concat dir "doc.crv")))
       (should (equal (buffer-file-name) (concat dir "doc.crv")))
       ;; 0.2 renamed `migrate --from' to `import --from' (C2-T-007, C2-T-033).
       (should (equal (buffer-string) "import --from markdown\n*bold*\n"))))))

(ert-deftest carve-test-import-declined-overwrite-keeps-the-target ()
  (carve-test--with-stub-cli
   "echo new"
   (lambda (dir)
     (let ((src (expand-file-name "doc.md" dir))
           (target (expand-file-name "doc.crv" dir)))
       (write-region "x\n" nil src)
       (write-region "old\n" nil target)
       (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) nil)))
         (should-error (carve-import-file src) :type 'user-error))
       (should (equal (with-temp-buffer
                        (insert-file-contents target)
                        (buffer-string))
                      "old\n"))))))

(ert-deftest carve-test-import-reports-cli-errors ()
  (carve-test--with-stub-cli
   "echo 'carve import: cannot read' >&2; exit 2"
   (lambda (dir)
     (let ((src (expand-file-name "doc.html" dir)))
       (write-region "<p>x</p>\n" nil src)
       (should-error (carve-import-file src) :type 'user-error)
       (should-not (file-exists-p (expand-file-name "doc.crv" dir)))
       (should (string-match-p "cannot read"
                               (with-current-buffer "*Carve Import*"
                                 (buffer-string))))))))

(ert-deftest carve-test-import-empty-output-is-an-error ()
  "A CLI that exits 0 with no output (carve-js 0.1.7's bin) writes nothing."
  (carve-test--with-stub-cli
   "exit 0"
   (lambda (dir)
     (let ((src (expand-file-name "doc.md" dir)))
       (write-region "# x\n" nil src)
       (should-error (carve-import-file src) :type 'user-error)
       (should-not (file-exists-p (expand-file-name "doc.crv" dir)))))))

(ert-deftest carve-test-import-missing-cli-writes-nothing ()
  (let* ((dir (file-name-as-directory (make-temp-file "carve-import" t)))
         (src (expand-file-name "doc.md" dir))
         (carve-command (expand-file-name "no-such-carve" dir)))
    (unwind-protect
        (progn
          (write-region "# x\n" nil src)
          (let ((err (should-error (carve-import-file src) :type 'user-error)))
            (should (string-match-p "not found" (cadr err))))
          (should-not (file-exists-p (expand-file-name "doc.crv" dir))))
      (delete-directory dir t))))

(ert-deftest carve-test-import-is-utf-8-whatever-the-locale ()
  "Output is decoded and written as UTF-8 even under a Latin-1 setup."
  (carve-test--with-stub-cli
   "printf 'caf\\303\\251 \\342\\206\\222\\n'"
   (lambda (dir)
     (let ((src (expand-file-name "doc.md" dir))
           (target (expand-file-name "doc.crv" dir))
           (default-process-coding-system '(latin-1 . latin-1)))
       (write-region "x\n" nil src)
       (carve-import-file src)
       (should (equal (buffer-string) "café →\n"))
       (should (equal (with-temp-buffer
                        (set-buffer-multibyte nil)
                        (insert-file-contents-literally target)
                        (buffer-string))
                      (encode-coding-string "café →\n" 'utf-8)))))))

(ert-deftest carve-test-import-passes-a-spaced-file-name-as-one-argument ()
  (carve-test--with-stub-cli
   "printf '%s\\n' \"$4\""
   (lambda (dir)
     (let ((src (expand-file-name "my notes.md" dir)))
       (write-region "x\n" nil src)
       (should (equal (carve-import-file src) (concat dir "my notes.crv")))
       (should (equal (buffer-string) (concat src "\n")))))))

(ert-deftest carve-test-import-leaves-no-temporary-files ()
  (carve-test--with-stub-cli
   "echo new"
   (lambda (dir)
     (let ((src (expand-file-name "doc.md" dir))
           (tmp (file-name-as-directory (expand-file-name "tmp" dir))))
       (make-directory tmp)
       (write-region "x\n" nil src)
       (write-region "old\n" nil (expand-file-name "doc.crv" dir))
       (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) nil)))
         (let ((temporary-file-directory tmp))
           (should-error (carve-import-file src) :type 'user-error)))
       (should-not (directory-files tmp nil "\\`[^.]"))))))

(ert-deftest carve-test-import-asks-before-discarding-unsaved-target-edits ()
  (carve-test--with-stub-cli
   "echo new"
   (lambda (dir)
     (let ((src (expand-file-name "doc.md" dir))
           (asked nil))
       (write-region "x\n" nil src)
       (with-current-buffer (find-file-noselect (expand-file-name "doc.crv" dir))
         (insert "unsaved\n")
         (cl-letf (((symbol-function 'y-or-n-p)
                    (lambda (_) (setq asked t) nil)))
           (should-error (carve-import-file src) :type 'user-error))
         (should asked)
         (should (equal (buffer-string) "unsaved\n")))))))

(ert-deftest carve-test-fill-reads-comments-quotes-and-narrowing ()
  (pcase-dolist
      (`(,text ,at ,from ,want)
       '(("Read {% ` %} %% note\nKeep `this` visible.\n" "Read" 1
          "Read {% ` %} %% note\nKeep `this` visible.\n")
         ("= Heading\n> first\n> second\n" "first" 1 "= Heading\n> first second\n")
         ("Read %% `\nKeep `a   b` ok\nnow\n" "Keep" 1
          "Read %% `\nKeep `a   b` ok now\n")
         ("Read {% ` %} then `a   b` ok\nnow\n" "Read" 1
          "Read {% ` %} then `a   b` ok now\n")
         ("> = Heading\n    ordinary\n    text\n" "ordinary" 1
          "> = Heading\n    ordinary text\n")
         ("  = Heading\n  > first\n  > second\n" "first" 1
          "  = Heading\n  > first second\n")
         ("Read {title=\"{#\"} %% hi\nKeep `#}` visible.\n" "Read" 1
          "Read {title=\"{#\"} %% hi\nKeep `#}` visible.\n")
         ("= Heading\n  > first\n  > second\n" "first" 1
          "= Heading\n  > first\n  > second\n")
         ("Read {#x {% #} %% hi\nKeep `%}` visible.\n" "Read" 1
          "Read {#x {% #} %% hi\nKeep `%}` visible.\n")
         ("Read {# test {% #} %% hi\nKeep `%}` visible.\n" "Read" 1
          "Read {# test {% #} %% hi\nKeep `%}` visible.\n")
         ("Read `abc   def` here\nnow\n" "bc" 8 "Read `abc   def` here now\n")))
    (with-temp-buffer
      (insert text)
      (carve-mode)
      (narrow-to-region from (point-max))
      (goto-char (point-min))
      (search-forward at)
      (backward-char)
      (fill-paragraph)
      (widen)
      (should (equal (buffer-substring-no-properties (point-min) (point-max))
                     want)))))

(ert-deftest carve-test-fill-keeps-continued-headings ()
  (dolist (pos '(7 11))
    (should (equal (carve-test--fill "= A\n  = B\nbody\n" pos)
                   "= A\n  = B\nbody\n"))))

(ert-deftest carve-test-fill-restores-blanks-after-an-error ()
  (with-temp-buffer
    (insert "Read `one two` and `three four` now\nmore")
    (carve-mode)
    (put-text-property 16 19 'read-only t)
    (goto-char (point-min))
    (setq fill-column 20)
    (should-error (fill-paragraph) :type 'text-read-only)
    (should-not (string-match-p "[\1-\10]" (buffer-string)))))

(defun carve-test--faces-in (text)
  "Return the fontified pieces of TEXT as a list of (PIECE . FACE)."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (font-lock-ensure)
    (let ((pos (point-min)) pieces)
      (while (< pos (point-max))
        (let ((next (next-single-property-change pos 'face nil (point-max)))
              (face (get-text-property pos 'face)))
          (when face
            (push (cons (buffer-substring-no-properties pos next) face) pieces))
          (setq pos next)))
      (nreverse pieces))))

(defun carve-test--should-paint (cases)
  "Check that each of CASES, (TEXT PIECE...), is painted as exactly its PIECEs.
A PIECE is (TEXT . FACE) with FACE a symbol without `carve-' and `-face'."
  (dolist (case cases)
    (should (equal (cons (car case) (carve-test--faces-in (car case)))
                   (cons (car case)
                         (mapcar (lambda (piece)
                                   (cons (car piece)
                                         (intern (format "carve-%s-face"
                                                         (cdr piece)))))
                                 (cdr case)))))))

(ert-deftest carve-test-every-face-is-visible ()
  "Each face differs from ordinary text, through a parent or by itself."
  (dolist (face (face-list))
    (when (string-match-p "\\`carve-.*-face\\'" (symbol-name face))
      (let ((parent (face-attribute face :inherit)))
        (should-not (equal (list face parent) (list face 'default)))
        (should (or (not (eq parent 'unspecified))
                    (seq-some (lambda (attribute)
                                (not (eq (face-attribute face attribute)
                                         'unspecified)))
                              '(:foreground :background :weight :slant
                                :underline :strike-through :box))))))))

(ert-deftest carve-test-every-marker-has-a-face ()
  "No marker of a construct is left in the default face."
  (dolist (case '(("> a" ">") ("- a" "-") ("* a" "*") (". a" ".") ("1. a" "1.")
                  ("a. a" "a.") ("iv. a" "iv.") ("a) a" "a)") ("A.  a" "A.")
                  ("- [ ] a" "[ ]") ("- [x] a" "[x]") ("- [/] a" "[/]")
                  ("- [!] a" "[!]") ("- [>] a" "[>]") ("- [?] a" "[?]")
                  ("- [-] a" "[-]") ("- [_] a" "[_]") ("1. [x] a" "[x]")
                  ("= a" "=") ("## a" "##") ("***" "***") ("> ***" "***")
                  (":: a\n: b" "::") (":: a\n: b" ": b")
                  ("::: note" ":::") ("::: note \"T\"" "\"T\"")
                  ("::: [L]" "[L]") ("::: note {.c}" "{.c}")
                  ("> ::: note" "note") ("| a |" "|") ("|= a |" "|=")
                  ("|{.c} a |" "{.c}") ("| a |\n| ^ |" "^") ("| a | < |" "<")
                  ("| a |\n+ b |" "+") ("[r]: u" "[r]:") ("[r]: u" "u")
                  ("[r]: u \"T\"" "\"T\"") ("[^1]: a" "[^1]:") ("[^1]" "[^1]")
                  ("[a](u)" "[") ("![a](u)" "![") ("[a]{.c}" "{.c}")
                  ("[a]{kbd}" "{kbd}") ("*a*{k=v}" "{k=v}")
                  ("![a](u){width=100}" "{width=100}") ("<tel:+49>" "<tel:+49>")
                  ("<ftp://a.b>" "<ftp") ("<https://a.b>" "<https")
                  ("<a@b.de>" "<a@b.de>") ("</#a>" "</#") (":kbd[a]" ":kbd[")
                  ("::youtube[a]" "::youtube[") (":smile:" ":smile:")
                  ("`a`" "`") ("$`a`" "$") ("```\na\n```" "```")
                  ("%% a" "%%") ("%%%\na\n%%%" "%%%") ("{+a+}" "{+")
                  ("{{ a.crv }}" "{{") ("@user" "@") ("#tag" "#")
                  ("- - a" "- a") ("- = a" "=") ("- | a |" "|") ("- ::: note" ":::")
                  ("- :: a" "::") ("- ***" "***") ("- > a" ">")))
    (should-not (equal (list case nil)
                       (list case (carve-test--face-at (concat (car case) "\n")
                                                       (cadr case)))))))

(ert-deftest carve-test-task-box-takes-every-state-and-marker ()
  (carve-test--should-paint
   '(("- [/] a\n" ("-" . list-marker) ("[/]" . markup))
     ("-{.c} [x] a\n" ("-" . list-marker) ("{.c}" . attribute) ("[x]" . markup))
     ("1. [!] a\n" ("1." . list-marker) ("[!]" . markup))
     ("> - [?] a\n" (">" . blockquote) ("-" . list-marker) ("[?]" . markup))
     ("- [o] a\n" ("-" . list-marker))
     ("-  [ ] a\n" ("-" . list-marker)))))

(ert-deftest carve-test-blocks-behind-a-list-marker ()
  "A list item may start with a block, and that block with another one."
  (carve-test--should-paint
   '(("- - a\n" ("-" . list-marker) ("-" . list-marker))
     ("- 1. a. b\n" ("-" . list-marker) ("1." . list-marker) ("a." . list-marker))
     ("- = H\n" ("-" . list-marker) ("=" . markup) ("H" . heading))
     ("- [x] = H\n" ("-" . list-marker) ("[x]" . markup) ("=" . markup)
      ("H" . heading))
     ("- > - a\n" ("-" . list-marker) (">" . blockquote) ("-" . list-marker))
     ("- ***\n" ("-" . list-marker) ("***" . markup))
     ("- :: T\n  : D\n" ("-" . list-marker) ("::" . markup) (":" . markup))
     ("- ::x[a]{.c}\n" ("-" . list-marker) ("::x[" . markup) ("a" . link-text)
      ("]" . markup) ("{.c}" . attribute))
     ("- ::: note \"T\"\n  x\n  :::\n" ("-" . list-marker) (":::" . admonition)
      ("note" . admonition) ("\"T\"" . link-text) (":::" . admonition))
     ("- | a |\n  | ^ |\n  + b |\n" ("-" . list-marker) ("|" . table) ("|" . table)
      ("|" . table) ("^" . table) ("|" . table) ("+" . table) ("|" . table))
     ("- `a\n  b. | c |\n  *d*`\n" ("-" . list-marker)
      ("`a\n  b. | c |\n  *d*`" . code))
     ("- a\n  2. b\n" ("-" . list-marker))
     ("> - a\n>   2. b\n" (">" . blockquote) ("-" . list-marker) (">" . blockquote))
     ("- a\n  1. b\n  2. c\n" ("-" . list-marker) ("1." . list-marker)
      ("2." . list-marker))
     ("text\n- = H\n")
     ("- + a\n" ("-" . list-marker))
     ("- >a\n" ("-" . list-marker))
     ("- -\n" ("-" . list-marker))
     ("- a - b\n" ("-" . list-marker))
     ("- `- - a`\n" ("-" . list-marker) ("`- - a`" . code)))))

(ert-deftest carve-test-break-in-a-quote ()
  (carve-test--should-paint
   '(("> a\n> ***\n" (">" . blockquote) (">" . blockquote) ("***" . markup))
     ("text\n> ***\n"))))

(ert-deftest carve-test-any-attribute-block-behind-an-element ()
  (carve-test--should-paint
   '(("*a*{k=v}\n" ("*a*" . bold) ("{k=v}" . attribute))
     ("*a*{.c}{k=v}\n" ("*a*" . bold) ("{.c}{k=v}" . attribute))
     ("`a`{k=v}\n" ("`a`" . code) ("{k=v}" . attribute))
     (":smile:{k=v}\n" (":smile:" . symbol) ("{k=v}" . attribute))
     ("a[^1]{k=v}\n" ("[^1]" . footnote) ("{k=v}" . attribute))
     ("[a]{kbd}\n" ("[" . markup) ("a" . link-text) ("]" . markup)
      ("{kbd}" . attribute))
     ("![a](u){width=100}\n" ("![" . markup) ("a" . link-text) ("](" . markup)
      ("u" . url) (")" . markup) ("{width=100}" . attribute))
     ("*a*{1=2}\n" ("*a*" . bold))
     ("*a* {k=v}\n" ("*a*" . bold))
     ("</#a>{k=v}\n" ("</#a>" . url))
     ("@user{k=v}\n" ("@user" . mention))
     ("word{k=v} f(u){k=v} \\*{k=v}\n" ("\\*" . markup)))))

(ert-deftest carve-test-reference-definition-parts ()
  (carve-test--should-paint
   '(("[r]: u\n" ("[r]:" . footnote) ("u" . url))
     ("[r]: u \"T\" {.c}\n" ("[r]:" . footnote) ("u" . url) ("\"T\"" . link-text)
      ("{.c}" . attribute))
     ("[r]: u 'T'\n" ("[r]:" . footnote) ("u" . url) ("'T'" . link-text)))))

(ert-deftest carve-test-table-cell-attributes ()
  (carve-test--should-paint
   '(("|{.c} a |{colspan=2} b |\n" ("|" . table) ("{.c}" . attribute) ("|" . table)
      ("{colspan=2}" . attribute) ("|" . table))
     ("|={.c}{.d} a |\n" ("|=" . table) ("{.c}{.d}" . attribute) ("|" . table))
     ("| a |\n|{.c} ^ |\n" ("|" . table) ("|" . table) ("|" . table)
      ("{.c}" . attribute) ("^" . table) ("|" . table))
     ("| {.c} a |\n" ("|" . table) ("|" . table)))))

(ert-deftest carve-test-div-title-and-label ()
  (carve-test--should-paint
   '(("::: note \"T\" [L]\nx\n:::\n" (":::" . admonition) ("note" . admonition)
      ("\"T\"" . link-text) ("[L]" . link-text) (":::" . admonition))
     ("::: \"T\"\nx\n:::\n" (":::" . admonition) ("\"T\"" . link-text)
      (":::" . admonition))
     ("::: [L] \"T\"\nx\n:::\n" (":::" . admonition) ("[L]" . link-text)
      (":::" . admonition))
     ("::: note 'T'\nx\n:::\n" (":::" . admonition) ("note" . admonition)
      (":::" . admonition))
     ("::: [L]{k=v} x\na\n:::\n" (":::" . admonition) ("[L]" . link-text)
      (":::" . admonition))
     ("see ::: note \"T\"\n"))))

(ert-deftest carve-test-autolink-takes-any-scheme ()
  (carve-test--should-paint
   '(("<tel:+49123> <ftp://a.b>\n" ("<tel:+49123>" . url) ("<ftp://a.b>" . url))
     ("<a b:c> <1a:b> \\<ftp://a>\n" ("\\<" . markup))
     ("`<ftp://a>`\n" ("`<ftp://a>`" . code)))))

(ert-deftest carve-test-list-below-a-finished-line ()
  "An ordered list starts with any number where no text is open."
  (carve-test--should-paint
   '(("> 1. a\n> 2. B. Smith\n" (">" . blockquote) ("1." . list-marker)
      (">" . blockquote) ("2." . list-marker))
     ("> 1. a\n>    2. b\n" (">" . blockquote) ("1." . list-marker)
      (">" . blockquote))
     ("- = H\n  2. x\n" ("-" . list-marker) ("=" . markup) ("H" . heading)
      ("2." . list-marker))
     ("- = H\n   2. x\n" ("-" . list-marker) ("=" . markup) ("H" . heading))
     ("> - = H\n>   2. x\n" (">" . blockquote) ("-" . list-marker)
      ("=" . markup) ("H" . heading) (">" . blockquote) ("2." . list-marker)))))

(ert-deftest carve-test-table-in-an-indented-quote ()
  (carve-test--should-paint
   '(("  > - | a |\n>   | ^ |\n" (">" . blockquote) ("-" . list-marker)
      ("|" . table) ("|" . table) (">" . blockquote) ("|" . table)
      ("^" . table) ("|" . table)))))

(ert-deftest carve-test-quoted-break-below-a-finished-block ()
  (carve-test--should-paint
   '(("- | a |\n  > ***\n" ("-" . list-marker) ("|" . table) ("|" . table)
      ("***" . markup))
     ("- ***\n  > ***\n" ("-" . list-marker) ("***" . markup) ("***" . markup))
     ("- a\n  > ***\n" ("-" . list-marker)))))

;; Each case is a table and the number of its merged cells (C2-B-172 to 174).
(ert-deftest carve-test-span-mark-needs-a-cell-to-merge-with ()
  (dolist (case '(("| a |\n| ^ |\n" . 1) ("| a |\n|= ^ |\n" . 1)
                  ("| a |\n|{.c} ^ |\n" . 1) ("|= a |\n| b | < |\n" . 1)
                  ("- | a |\n  | ^ |\n" . 1) ("  | a |\n| ^ |\n" . 1)
                  ("| a |\n%% c\n| ^ |\n" . 1)
                  ;; The groups of the table.
                  ("|= a |\n| ^ |\n" . 0) ("|= a |\n|= ^ |\n" . 1)
                  ("|= a |= b |\n| ^ |= c |\n" . 1)
                  ("|= a | b |\n| ^ | c |\n" . 1)
                  ("{header-rows=0}\n|= a |\n| ^ |\n" . 1)
                  ("{header-rows=2}\n| a |\n| ^ |\n| ^ |\n" . 1)
                  ("{footer-rows=1}\n| a |\n| ^ |\n" . 0)
                  ("{body-rows=\"1,1\"}\n| a |\n| ^ |\n" . 0)
                  ;; Bodies that do not add up are none, and a head comes first.
                  ("{body-rows=\"1,1\"}\n| a |\n| ^ |\n| ^ |\n" . 2)
                  ("{body-rows=\"1, 2\"}\n| a |\n| ^ |\n| ^ |\n" . 1)
                  ("{header-rows=2 footer-rows=1}\n| a |\n| ^ |\n" . 1)
                  ("{header-rows=1 footer-rows=2}\n| a |\n| ^ |\n" . 0)
                  ("{footer-rows=1}\n|= a |\n|= ^ |\n" . 1)
                  ;; The attributes that belong to the table, the last one wins.
                  ("{title=\"x header-rows=1 y\"}\n| a |\n| ^ |\n" . 1)
                  ("text\n{header-rows=1}\n| a |\n| ^ |\n" . 1)
                  ("{header-rows=1}\n\n| a |\n| ^ |\n" . 1)
                  ("{header-rows=1}\n%% c\n{.x}\n| a |\n| ^ |\n" . 0)
                  ("{header-rows=1}\n{header-rows=2}\n| a |\n| ^ |\n" . 1)
                  ("{header-rows=2 header-rows=1}\n| a |\n| ^ |\n" . 0)
                  ("{header-rows=x}\n| a |\n| ^ |\n" . 1)
                  ("> {header-rows=1}\n> | a |\n> | ^ |\n" . 0)
                  ("- {header-rows=1}\n  | a |\n  | ^ |\n" . 0)
                  ("[^a]: {header-rows=1}\n  | a |\n  | ^ |\n" . 0)
                  ("- {header-rows=1}\n| a |\n| ^ |\n" . 1)
                  ("- [ ] {header-rows=1}\n  | a |\n  | ^ |\n" . 0)
                  ("- {header-rows=1}\n | a |\n | ^ |\n" . 0)
                  ("- - {header-rows=1}\n  | a |\n  | ^ |\n" . 1)
                  ("- x\n  {header-rows=1}\n  | a |\n  | ^ |\n" . 1)
                  ("{header-rows}\n| a |\n| ^ |\n" . 0)
                  ("{.x Header-Rows=\"1\"}\n| a |\n| ^ |\n" . 0)
                  ("{header-rows=\"1,2\"}\n| a |\n| ^ |\n" . 1)
                  ;; A cell of two columns, and a missing one.
                  ("| a | < |\n| ^ | ^ |\n" . 1) ("| a |\n| b | ^ |\n" . 0)
                  ("| a | < | b |\n| x | y | ^ |\n" . 2)
                  ("| a | b |\n| ^ | < |\n" . 1) ("| < | < |\n" . 1)
                  ("| a | b |\n| ^ | b |\n| ^ | b |\n" . 2)
                  ("| a |\n+ x | y |\n| b | ^ |\n" . 1)
                  ;; Another table.
                  ("- | a |\n- | ^ |\n" . 0) ("- | a |\n| ^ |\n" . 0)
                  ("- - | a |\n  | ^ |\n" . 0) ("> | a |\n| ^ |\n" . 0)
                  ("- x\n\n  | a |\n| ^ |\n" . 0)))
    (should (equal (cons (car case)
                         (seq-count (lambda (piece)
                                      (and (member (car piece) '("^" "<"))
                                           (eq (cdr piece) 'carve-table-face)))
                                    (carve-test--faces-in (car case))))
                   case))))

(ert-deftest carve-test-long-table-is-read-once ()
  "Every row of a table uses the same reading of it."
  (let ((calls 0))
    (cl-letf* ((read (symbol-function 'carve--table-read-rows))
               ((symbol-function 'carve--table-read-rows)
                (lambda () (setq calls (1+ calls)) (funcall read))))
      (carve-test--faces-in (apply #'concat (make-list 200 "| a | ^ |\n"))))
    (should (= calls 1))))

(ert-deftest carve-test-line-block-text-opens-no-block ()
  "Every line of a line block is text, its inline markup aside (C2-B-123)."
  (dolist (line '("- a" "1. b" "# h" "> q" ":: t" "| a |" "***" "^ c" "[^x]: z"
                  "*[A]: b" "{.x}" "[r]: /u" "::ext[y]" "::: note" "::: figure"))
    (dolist (form '("::: |\n%s\n:::\n" "::: |\n%s\n" "> ::: |\n> %s\n> :::\n"
                    "- ::: |\n  %s\n  :::\n" "::: |\na\n\n%s\n:::\n"))
      (let ((text (format form line)))
        (ert-info (text)
          (should-not (carve-test--face-at text line))))))
  ;; An opener takes attributes.
  (should-not (carve-test--face-at "::: | {.x}\n# a\n:::\n" "# a"))
  (should (equal (carve-test--text-with-face "::: |\n- @u\n:::\n- b\n" 'carve-mention-face)
                 "@u"))
  (should (equal (carve-test--text-with-face "::: |\n- @u\n:::\n- b\n"
                                             'carve-list-marker-face)
                 "-")))

(ert-deftest carve-test-block-behind-a-description-or-footnote ()
  (dolist (marker '(":: t\n: " "> :: t\n> : " "- :: t\n  : " "[^1]: " "[^a b]: "))
    (pcase-dolist (`(,block ,search ,face)
                   '(("- a" "- a" carve-list-marker-face)
                     ("- - [ ] a" "[ ]" carve-markup-face)
                     ("2. a" "2." carve-list-marker-face)
                     ("# h" "h" carve-heading-face)
                     ("| a |" "|" carve-table-face)
                     ("> q" "> q" carve-blockquote-face)
                     ("***" "***" carve-markup-face)
                     ("::: note" "note" carve-admonition-face)))
      (let ((text (concat marker block "\n")))
        (ert-info (text)
          (should (carve-test--face-includes
                   (with-temp-buffer
                     (insert text) (carve-mode) (font-lock-ensure)
                     (goto-char (point-max))
                     (search-backward search)
                     (get-text-property (point) 'face))
                   face))))))
  (should-not (carve-test--face-at "x\n[^1]: - a\n" "- a"))
  (should-not (carve-test--face-at ":: - a\n" "- a")))

(ert-deftest carve-test-indented-line-opens-a-paragraph ()
  (dolist (text '("\t>:::\n## H\n" " x\n## H\n" "a\n\n  x\n## H\n"
                  "- a\n\n  x\n## H\n" "::: note\n  x\n## H\n:::\n"
                  ;; So do a caret line without a block and quoted text.
                  "^ c\n## H\n" "> a\n## H\n" "> - a\n## H\n"))
    (ert-info (text) (should-not (carve-test--face-at text "## H"))))
  (dolist (text '("  x\n\n## H\n" "| a |\n^ c\n## H\n" "> a\n^ c\n## H\n"
                  "> # a\n## H\n"))
    (ert-info (text)
      (should (eq (carve-test--face-at text "## H") 'carve-markup-face))))
  (should-not (carve-test--face-at "\tx\n1. a\n" "1."))
  (should-not (carve-test--face-at "> a\n- b\n" "- b"))
  (should (eq (carve-test--face-at "- a\n\n  x\n- b\n" "- b")
              'carve-list-marker-face)))

(ert-deftest carve-test-blocks-past-the-nesting-limit-are-text ()
  "At most 200 blocks are open at once (C2-B-190)."
  (pcase-dolist (`(,block . ,depth) '(("::: x" . 199) (":: t" . 199) ("- a" . 198)
                                      ("# h" . 200) ("***" . 200) ("| a |" . 200)))
    (dolist (extra '(0 1))
      (let ((text (concat (apply #'concat (make-list (+ depth extra) "> ")) block "\n")))
        (ert-info ((format "%s behind %d markers" block (+ depth extra)))
          (should (eq (null (carve-test--face-at text block)) (= extra 1)))))))
  (should (= 200 (length (carve-test--text-with-face
                          (concat (apply #'concat (make-list 201 "> ")) "a\n")
                          'carve-blockquote-face)))))

(ert-deftest carve-test-literal-attribute-block-is-text ()
  "Nothing in an attribute block without a host is markup (C2-I-036)."
  (carve-test--should-paint
   '(("a {k=<http://y>} b\n") ("a {k=\"*b* `c` [l](u) -- @u\"} b\n")
     ("a {.b}{k=\"@u\"}\n") ("a{k=\"@u\"}\n")
     ("\\{title=\"@user\"}\n" ("\\{" . markup) ("@user" . mention))
     ("a {k=\"@u\" b\n" ("@u" . mention)) ("a {@u}\n" ("@u" . mention))
     ("*a {k=\"b*\"} c*\n" ("*a {k=\"b*\"} c*" . bold))
     ;; A delimiter in a value pairs with nothing outside.
     ("x {k=\"`\"} then `code` b\n" ("`code`" . code))
     ("x {k=\"{%\"} then %} b\n")
     ("a {k=\" %% \"} @u\n" ("@u" . mention))
     ("`a {k=\"` x` b\"} c\n" ("`a {k=\"`" . code))
     ;; A pipe cuts the braces apart, unless a code span holds it.
     ("| {k=\"x | *b* y\"} |\n" ("|" . table) ("|" . table) ("*b*" . bold)
      ("|" . table))
     ("| {k=\"x ` | ` y\"} |\n" ("|" . table) ("|" . table))
     ("| x {k=\"a|b\"} c `d` | `e` |\n" ("|" . table) ("|" . table)
      ("`d`" . code) ("|" . table) ("`e`" . code) ("|" . table))
     ("x \\{k=\"`y`\"} b\n" ("\\{" . markup) ("`y`" . code)))))

(ert-deftest carve-test-quote-markers-around-a-line-block ()
  "The markers in front of the text of a line block are no text."
  (pcase-dolist (`(,text . ,count) '(("> ::: |\n> - a\n> > b\n> :::\n" . 4)
                                     ("> > ::: |\n> > > b\n> > :::\n" . 6)
                                     ("::: |\n> a\n> > b\n:::\n" . 0)
                                     ("> > > a > b\n" . 3)))
    (ert-info (text)
      (should (= count (length (carve-test--text-with-face
                                text 'carve-blockquote-face)))))))

(ert-deftest carve-test-new-table-row-refontifies-the-rows-above ()
  "A row that moves the foot of a table changes the rows above it."
  (with-temp-buffer
    (rename-buffer (generate-new-buffer-name "carve-jit-table"))
    (insert "{footer-rows=2}\n| a |\n| ^ |\n| ^ |\n")
    (carve-mode)
    (let ((noninteractive nil)) (font-lock-mode 1))
    (font-lock-ensure)
    (let ((mark (progn (goto-char (point-min)) (search-forward "^") (1- (point)))))
      (should-not (get-text-property mark 'face))
      (goto-char (point-max))
      (insert "| ^ |\n")
      (font-lock-ensure)
      (should (eq (get-text-property mark 'face) 'carve-table-face))
      ;; Without the new row it is in the foot again.
      (forward-line -1)
      (delete-region (point) (point-max))
      (font-lock-ensure)
      (should-not (get-text-property mark 'face)))))

(ert-deftest carve-test-names-behind-any-sign ()
  "A letter, a digit, a backslash or the start of a value makes a name text."
  (carve-test--should-paint
   `(("\"@user\" '#tag' _@user\n" ("@user" . mention) ("#tag" . tag)
      ("@user" . mention))
     ("a@user 1#tag é@user\n")
     ("\\@user\n" ("\\@" . markup))
     ("#café @café {#café} {#a}\n")
     ("</#a|text> </#a>\n" ("</#a>" . url))
     ("</#a|@user>\n")
     ("-@user @alice,@bob x=\"@u\" @a.@b @a-\n" ("@user" . mention)
      ("@alice" . mention) ("@bob" . mention) ("@u" . mention) ("@a" . mention)
      ("@b" . mention) ("@a" . mention))
     ("|@user|#tag|\n" ("|" . table) ("@user" . mention) ("|" . table)
      ("#tag" . tag) ("|" . table))
     ("a {title=\"@user\"} {title='@user'} {#id data=#tag}\n")
     ("| {title=\"a | @user\"} |\n" ("|" . table) ("|" . table)
      ("@user" . mention) ("|" . table))
     (">#tag.é *@user.b.é\n")
     ("a {title=\"b|@user\"} {title=\"b,@user\"}\n")
     ("{#a}#b (#tag.\n" ("#b" . tag) ("#tag" . tag)))))

(ert-deftest carve-test-include-option-without-a-value ()
  (carve-test--should-paint
   '(("{{ a.crv @code }}\n" ("{{" . markup) ("a.crv" . include)
      ("@code" . include-option) ("}}" . markup)))))

(ert-deftest carve-test-long-list-reads-each-line-once ()
  "Coloring a list does not read the lines above again for every item."
  (let ((calls 0))
    (cl-letf* ((kind (symbol-function 'carve--line-kind))
               ((symbol-function 'carve--line-kind)
                (lambda () (setq calls (1+ calls)) (funcall kind))))
      (carve-test--faces-in (apply #'concat (make-list 90 "- a\n"))))
    (should (< calls 900))))

(provide 'carve-mode-tests)

;;; carve-mode-tests.el ends here

;;;; Carve 0.2

(ert-deftest carve-test-equals-headings ()
  "`=' marks a heading beside `#' (C2-B-151, C2-B-152)."
  (dolist (src '("= Title\n" "== Section\n" "====== Six\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src "=") 'carve-markup-face))
    (should (carve-test--face-includes
             (carve-test--face-at src " ") nil)))
  (should (carve-test--face-includes
           (carve-test--face-at "== Section\n" "Section") 'carve-heading-face))
  ;; Seven markers, a bare run and a tab separator are text.
  (dolist (src '("======= x\n" "=\n" "=\tx\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "=") 'carve-markup-face))))

(ert-deftest carve-test-equals-headings-in-imenu-and-outline ()
  "Imenu and outline take `=' headings with their level."
  (with-temp-buffer
    (insert "= One\n\ntext\n\n== Two\n\n# Three\n")
    (carve-mode)
    (should (equal (mapcar #'car (carve--imenu-create-index))
                   '("One" " Two" "Three")))
    (goto-char (point-min))
    (forward-line 4)
    (should (looking-at outline-regexp))
    (should (= (funcall outline-level) 2))))

(ert-deftest carve-test-block-lines-under-text-are-text ()
  "Directly under paragraph or item text these lines are lazy text (U-001 to U-010)."
  (pcase-dolist (`(,src ,at ,face)
                 '(("text\n# H\n" "# H" carve-heading-face)
                   ("text\n= H\n" "H\n" carve-heading-face)
                   ("text\n> q\n" ">" carve-blockquote-face)
                   ("text\n{.x}\n" "{.x}" carve-attribute-face)
                   ("text\n[x]: /u\n" "[x]:" carve-footnote-face)
                   ;; `[^n]' itself is now an inline reference; the colon is text.
                   ("text\n[^n]: x\n" ": x" carve-footnote-face)
                   ("text\n*[A]: b\n" "*[A]:" carve-markup-face)
                   ("text\n:: t\n" "::" carve-markup-face)
                   ("- item\n# H\n" "H\n" carve-heading-face)
                   ;; A comment-only line does not end the paragraph.
                   ("text\n%% c\n# H\n" "H\n" carve-heading-face)))
    (ert-info (src :prefix "Input: ")
      (should-not (carve-test--face-includes (carve-test--face-at src at) face)))))

(defun carve-test--headings (text)
  "Return the imenu labels of TEXT, checked against outline navigation.
Outline visits the headings at the start of a line."
  (with-temp-buffer
    (insert text)
    (carve-mode)
    (let ((index (carve--imenu-create-index)) lines)
      (when (boundp 'outline-search-function)
        (goto-char (point-min))
        (when (carve--outline-search nil nil nil t)
          (push (line-number-at-pos) lines))
        (while (progn (outline-next-heading) (not (eobp)))
          (push (line-number-at-pos) lines))
        (should (equal (nreverse lines)
                       (cl-loop for (_ . pos) in index
                                when (save-excursion (goto-char pos)
                                                     (zerop (current-indentation)))
                                collect (line-number-at-pos pos)))))
      (mapcar #'car index))))

(ert-deftest carve-test-headings-know-their-context ()
  "A region marker ends a paragraph, and indented lines continue a heading."
  (pcase-dolist
      (`(,text . ,want)
       '(("text\n%% #region demo\n= Head\n%% #endregion\n" "Head")
         ("text\n%% note\n= Head\n")
         ("= A\n  = B\ntext\n" "A")
         ("= A\n   b\n  c\n = B\n= C\n" "A" "C")
         ("  = A\n    = B\n" "A")
         ("> = A\n>   = B\n")
         ("= A\n  | a |\n  = B\n" "A" "B")
         ("= A\n  %% #region x\n  = B\n" "A" "B")
         ("= A\n%% note\n  = B\n" "A")
         ("= A\n= B\n" "A" "B")
         ("Intro\n%% #region demo\n  prose\n= Not one\n%% #endregion\n")
         ("Intro\n%% #region demo\n| a |\n^ cap\n= Head\n%% #endregion\n" "Head")
         ("- ```txt\n  data\n  data\n= End\n" "End")
         ("- parent\n  - %%%\n= End\n" "End")
         ("- %%%\n  data\n%% note\n= End\n" "End")
         ("| a |\n%% note\n^ cap\n= A\n" "A")
         ("    = A\n\t= B\n" "A" "B")
         ("| a |\n^ caption\n= A\n" "A")
         ("= Head\n\n= \n\n  == Sub\n\n= End\n" "Head" " Sub" "End")))
    (should (equal (carve-test--headings text) want)))
  ;; A list marker below a heading at its own column still opens an item.
  (should-not (carve-test--face-includes
               (carve-test--face-at "= A\n - x\n" "- x") 'carve-list-marker-face))
  (should (carve-test--face-includes
           (carve-test--face-at "- i\n\n  = A\n    - B\n" "- B")
           'carve-list-marker-face)))

(ert-deftest carve-test-long-paragraph-keeps-its-state ()
  "A paragraph has no longest length (C2-B-012)."
  (dolist (lines '(99 100 101 199 200 201 450))
    (let ((text (concat (apply #'concat (make-list lines "plain text\n"))
                        "= fake\n\n= Real\n")))
      (should (equal (carve-test--headings text) '("Real")))
      (should-not (carve-test--face-includes
                   (carve-test--face-at text "fake") 'carve-heading-face))))
  ;; An edit far above changes what a line far below is.
  (with-temp-buffer
    (insert "= H\n" (apply #'concat (make-list 450 "  plain\n")) "= Second\n")
    (carve-mode)
    (goto-char (point-min))
    (should (equal (mapcar #'car (carve--imenu-create-index)) '("H" "Second")))
    (insert "text\n")
    (should-not (carve--imenu-create-index))
    (delete-region (point-min) (point))
    (should (equal (mapcar #'car (carve--imenu-create-index)) '("H" "Second")))))

(ert-deftest carve-test-imenu-visits-each-region-once ()
  "Building the index does not search the fences above every heading."
  (with-temp-buffer
    (dotimes (_ 200) (insert "```txt\n= code\n```\n\n= Heading\n\n"))
    (carve-mode)
    (carve--verbatim-scan (point-max))
    (let ((calls 0))
      (cl-letf* ((find (symbol-function 'carve--verbatim-region-at))
                 ((symbol-function 'carve--verbatim-region-at)
                  (lambda (pos) (setq calls (1+ calls)) (funcall find pos))))
        (should (= (length (carve--imenu-create-index)) 200)))
      (should (= calls 0)))))

(ert-deftest carve-test-outline-search-is-set-in-the-first-buffer ()
  "Outline skips fences although nothing loaded it before the mode."
  (skip-unless (>= emacs-major-version 29))
  (let ((script
         (prin1-to-string
          '(with-temp-buffer
             (insert "= A\n\n```txt\n= Code\n```\n\n= B\n")
             (carve-mode)
             (outline-minor-mode 1)
             (goto-char (point-min))
             (outline-next-heading)
             (princ (line-number-at-pos))))))
    (with-temp-buffer
      (call-process (expand-file-name invocation-name invocation-directory)
                    nil t nil "-Q" "--batch"
                    "-l" (locate-library "carve-mode") "--eval" script)
      (should (equal (buffer-string) "7")))))

(ert-deftest carve-test-quoted-heading-ignores-the-quote-indentation ()
  (should (carve-test--face-includes
           (carve-test--face-at "> = First\n  > = Second\n" "Second")
           'carve-heading-face)))

(ert-deftest carve-test-paragraph-state-is-kept-per-reading ()
  "A walk through the same lines from outside the quote has its own record."
  (with-temp-buffer
    (dotimes (_ 99) (insert "  prose\n"))
    (insert "%% note\n%% note\n> quote\n= fake\n")
    (carve-mode)
    (forward-line -1)
    (carve--paragraph-state)
    (forward-line -1)
    (should (eq (carve--paragraph-state t) 'para))))

(ert-deftest carve-test-outline-changes-only-the-marker ()
  (pcase-dolist
      (`(,text ,command ,want)
       '(("= Alpha\n\n== Bravo\n" outline-promote "= Alpha\n\n= Bravo\n")
         ("== Bravo\n" outline-demote "=== Bravo\n")
         ("### Bravo\n" outline-promote "## Bravo\n")
         ("## Bravo\n" outline-demote "### Bravo\n")))
    (with-temp-buffer
      (insert text)
      (carve-mode)
      (outline-minor-mode 1)
      (goto-char (point-min))
      (search-forward "Bravo")
      (call-interactively command)
      (should (equal (buffer-string) want)))))

(ert-deftest carve-test-lazy-heading-lines-stay-out-of-navigation ()
  "A heading-shaped lazy line is text in a quote, imenu and outline (U-001)."
  (should-not (carve-test--face-includes
               (carve-test--face-at "> text\n> = H\n" "H\n") 'carve-heading-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> text\n>\n> = H\n" "H\n") 'carve-heading-face))
  (with-temp-buffer
    (insert "= One\ntext\n= Lazy\n\n== Two\n")
    (carve-mode)
    (should (equal (mapcar #'car (carve--imenu-create-index)) '("One" " Two")))
    (goto-char (point-min))
    (forward-line 1)
    (should (carve--outline-search nil nil nil nil))
    (should (= (line-number-at-pos) 5))))

(ert-deftest carve-test-block-lines-after-a-break-open-blocks ()
  "An interrupter ends the paragraph, so the line after it opens its block.
That is a blank line, a `***' break, a table row or a container closer."
  (pcase-dolist (`(,src ,at ,face)
                 '(("text\n\n# H\n" "H\n" carve-heading-face)
                   ("text\n***\n# H\n" "H\n" carve-heading-face)
                   ("| a |\n# H\n" "H\n" carve-heading-face)
                   ("::: note\nx\n:::\n# H\n" "H\n" carve-heading-face)
                   ("text\n\n> q\n" ">" carve-blockquote-face)
                   ("- a\n\n> q\n" ">" carve-blockquote-face)
                   ("text\n\n{.x}\n# H\n" "{.x}" carve-attribute-face)))
    (ert-info (src :prefix "Input: ")
      (should (carve-test--face-includes (carve-test--face-at src at) face)))))

(ert-deftest carve-test-tilde-run-opens-no-fence ()
  "A `~~~' run is text in 0.2 (U-116), so the lines after it are Carve."
  (should (carve-test--face-includes
           (carve-test--face-at "~~~\n*b*\n~~~\n" "*b*") 'carve-bold-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "~~~\n*b*\n~~~\n" "*b*") 'carve-code-face)))

(ert-deftest carve-test-bare-underline-strike-highlight-are-text ()
  "Bare `_x_', `~x~' and `=x=' are text (U-065 to U-067); braced forms mark."
  (pcase-dolist (`(,bare ,braced ,face)
                 '(("a _u_ b\n" "a {_u_} b\n" carve-underline-face)
                   ("a ~s~ b\n" "a {~s~} b\n" carve-strike-face)
                   ("a =h= b\n" "a {=h=} b\n" carve-highlight-face)))
    (should-not (carve-test--face-includes
                 (carve-test--face-at bare (substring bare 3 4)) face))
    (should (carve-test--face-includes
             (carve-test--face-at braced (substring braced 4 5)) face))))

(ert-deftest carve-test-plus-bullet-is-text ()
  "A `+' bullet is text in 0.2 (`djot-plus-bullet' rewrites it to `-')."
  (should-not (carve-test--face-includes
               (carve-test--face-at "+ item\n" "+") 'carve-list-marker-face)))

(ert-deftest carve-test-snippet-definition ()
  "A `{$name}: value' line at column 0 is a snippet definition (C2-B-236)."
  (let ((text "{$ver}: 0.2.3\nText after with *strong*.\n"))
    (should (carve-test--face-includes (carve-test--face-at text "$ver")
                                       'carve-snippet-face))
    (should (carve-test--face-includes (carve-test--face-at text "}:")
                                       'carve-markup-face))
    (should-not (carve-test--face-at text "0.2.3"))
    (should (carve-test--face-includes (carve-test--face-at text "*strong*")
                                       'carve-bold-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "{$brand .badge}{key=v}: Carve\n" "$brand")
           'carve-snippet-face)))

(ert-deftest carve-test-snippet-definition-refused ()
  "An id in the marker, no space, a lazy line or a list item is text."
  (dolist (case '(("{$v #x}: a\n" . "$v")
                  ("{$v}:x\n" . "$v")
                  ("para line\n{$lazy}: a\n" . "$lazy")
                  ("- item\n{$item}: a\n" . "$item")))
    (should-not (carve-test--face-includes
                 (carve-test--face-at (car case) (cdr case))
                 'carve-snippet-face))))

(ert-deftest carve-test-snippet-definition-ends-the-block ()
  "A definition is a one-line block, so a heading below it opens."
  (should (carve-test--face-includes
           (carve-test--face-at "{$v}: a\n= Heading\n" "Heading")
           'carve-heading-face)))

(ert-deftest carve-test-snippet-use ()
  "`{{ $name }}' is a snippet use, inline or alone (C2-I-128, C2-B-237)."
  (dolist (text '("Release {{ $ver }} out.\n" "{{ $ver }}\n"))
    (let ((face (carve-test--face-at text "$ver")))
      (should (carve-test--face-includes face 'carve-snippet-face))
      (should-not (carve-test--face-includes face 'carve-include-face))))
  (should (carve-test--face-includes
           (carve-test--face-at "{{ $ver }} with *strong*\n" "*strong*")
           'carve-bold-face)))

(ert-deftest carve-test-snippet-use-other-shapes-stay-includes ()
  "A `$' path that is no snippet name, or an option, keeps the include faces."
  (should (carve-test--face-includes
           (carve-test--face-at "See {{ $a.crv }} here\n" "$a.crv")
           'carve-include-face))
  (should (carve-test--face-includes
           (carve-test--face-at "See {{ $v @shift:1 }} here\n" "$v")
           'carve-include-face))
  (should-not (carve-test--face-at "No {{$v}} pad\n" "$v")))

(ert-deftest carve-test-snippet-use-not-in-an-include-path ()
  "A use spelled inside a quoted include path is part of the path (C2-I-128)."
  (let ((face (carve-test--face-at "See {{ \"a {{ $ver }}.crv\" }} here\n" "$ver")))
    (should (carve-test--face-includes face 'carve-include-face))
    (should-not (carve-test--face-includes face 'carve-snippet-face))))

(ert-deftest carve-test-snippet-use-escaped ()
  "`\\{{ $v }}' escapes the brace and makes no use (C2-I-128)."
  (should-not (carve-test--face-includes
               (carve-test--face-at "A \\{{ $v }} b\n" "$v")
               'carve-snippet-face)))

(ert-deftest carve-test-snippet-block-use-ends-the-block ()
  "A use alone on its line is a one-line block, so a heading below it opens."
  (should (carve-test--face-includes
           (carve-test--face-at "{{ $v }}\n= Heading\n" "Heading")
           'carve-heading-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at "text\n{{ $v }}\n= Heading\n" "Heading")
               'carve-heading-face)))

(ert-deftest carve-test-div-glued-name ()
  "A glued name opens a div; a glued title, label or sigil is text.
`:::note' opens the same div as `::: note' (C2-B-119)."
  (dolist (src '(":::note\nbody\n:::\n" ":::note[x]\n" "> :::note\n"))
    (should (carve-test--face-includes
             (carve-test--face-at src ":::")
             'carve-admonition-face)))
  (dolist (src '(":::[x]\n" ":::\"T\"\n" ":::>\n" "> :::[x]\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src ":::")
                 'carve-admonition-face))))

(ert-deftest carve-test-extension-inline-name-shape ()
  "An extension name never ends in `-' or `_' and never follows a colon.
A colon that is escaped does not count (C2-I-094, C2-I-129)."
  (dolist (src '("a :a-[x] b\n" "a :a_[x] b\n" "a :_[x] b\n" "std::vec[0]\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "[")
                 'carve-markup-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "a :a-b[x] b\n" ":a-b")
           'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "a \\::name[x] b\n" "name")
           'carve-markup-face)))

(ert-deftest carve-test-leaf-extension-line ()
  "`::name[label]{attrs}' alone on its line is a leaf extension (C2-B-238)."
  (let ((src "::youtube[dQw4w9WgXcQ]{title=\"T\" width=640}\n"))
    (should (carve-test--face-includes (carve-test--face-at src "::youtube")
                                       'carve-markup-face))
    (should (carve-test--face-includes (carve-test--face-at src "dQw4")
                                       'carve-link-text-face))
    (should (carve-test--face-includes (carve-test--face-at src "{title")
                                       'carve-attribute-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "> ::embed[]\n" "::embed")
           'carve-markup-face))
  (should (carve-test--face-includes
           (carve-test--face-at "::embed[a [b] \\] c]\n" "::embed")
           'carve-markup-face))
  ;; A one-line block: a heading right below it opens.
  (should (carve-test--face-includes
           (carve-test--face-at "::embed[x]\n= Heading\n" "Heading")
           'carve-heading-face)))

(ert-deftest carve-test-leaf-extension-line-refused ()
  "Trailing text, a lazy line or a term mark makes no leaf line.
The second colon of such a line opens no inline extension (C2-B-239)."
  (dolist (src '("::youtube[x] trailing\n" "text\n::youtube[x]\n"
                 "::youtube[x] trailing]\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "youtube")
                 'carve-markup-face)))
  (should-not (carve-test--face-includes
               (carve-test--face-at ":: term[x]\n" "term")
               'carve-link-text-face)))

(defun carve-test--opener-attribute-p (opener search &optional closer)
  "Return non-nil when SEARCH on OPENER has the attribute face.
OPENER opens a block with one body line, closed by CLOSER (default
the fence of a code block)."
  (carve-test--face-includes
   (carve-test--face-at (concat opener "\nbody\n" (or closer "```") "\n")
                        search)
   'carve-attribute-face))

(ert-deftest carve-test-code-fence-opener-attributes ()
  "The attribute run ending a code fence opener is an attribute (C2-B-254)."
  (dolist (case '(("```js {.x}" "{.x}")
                  ("```js{#a .b}" "{#a")
                  ("``` {.python}" "{.python}")
                  ("```{.x}" "{.x}")
                  ("```js \"T\" [L] {.x}{k=v}" "{.x}")
                  ("```js \"T\" [L] {.x}{k=v}" "{k=v}")
                  ("```js   {.x}\t" "{.x}")
                  ("```c++ {.x}" "{.x}")))
    (should (carve-test--opener-attribute-p (car case) (cadr case))))
  ;; The language word stays in the code face.
  (should (carve-test--face-includes
           (carve-test--face-at "```js {.x}\nbody\n```\n" "js")
           'carve-code-face)))

(ert-deftest carve-test-code-fence-opener-attributes-refused ()
  "A brace that opens no run ending the opener is no attribute (C2-B-254).
A raw fence takes none (C2-B-105), and a second space after the fence
leaves only further words (C2-B-122)."
  (dolist (case '(("```=html {.x}" "{.x}")
                  ("```js {.x} \"T\"" "{.x}")
                  ("```js} {.x}" "{.x}")
                  ("```  {.x}" "{.x}")
                  ("```js {.x} {.y}" "{.x}")
                  ("```js {.x} {.y}" "{.y}")
                  ("```js {1x}" "{1x}")
                  ("```js \"a`b\" {.x}" "{.x}")))
    (should-not (carve-test--opener-attribute-p (car case) (cadr case)))))

(ert-deftest carve-test-div-opener-attributes ()
  "The attribute run ending a div opener is an attribute (C2-B-254)."
  (dolist (case '(("::: note {.x}" "{.x}")
                  ("::: {.warning}" "{.warning}")
                  (":::note{#n}" "{#n}")
                  ("::: figure \"T\" [l] {#f}" "{#f}")
                  ("::: [l] {.x}" "{.x}")
                  ("::: note{.x}{.y}" "{.y}")
                  ("::: note \"Say \\\"hi\\\"\" {.x}" "{.x}")
                  ("::: note {t=\"a \\\"b\\\"\"}" "{t=")
                  ("::: note {.123}" "{.123}")
                  ("::: note {#-item}" "{#-item}")
                  ("::: note {_x=1}" "{_x=1}")
                  ("::: note {k=a{b}" "{k=a{b}")))
    (should (carve-test--opener-attribute-p (car case) (cadr case) ":::")))
  (should (carve-test--face-includes
           (carve-test--face-at "> ::: note {.x}\n> body\n> :::\n" "{.x}")
           'carve-attribute-face))
  (should (carve-test--face-includes
           (carve-test--face-at "::: note {.x}\nbody\n:::\n" "note")
           'carve-admonition-face)))

(ert-deftest carve-test-div-opener-attributes-refused ()
  "No run on a sigil div or a run with words behind it.
A sigil div takes no attributes (C2-B-122), and a brace that is not the
last part applies nothing (C2-B-254)."
  (dolist (case '(("::: > {.x}" "{.x}")
                  ("::: note {.x} \"T\"" "{.x}")
                  ("::: note {.x} {.y}" "{.x}")
                  ("::: note {.x} {.y}" "{.y}")
                  ("::: note {_x}" "{_x}")
                  ("::: note {k=a|b}" "{k=a|b}")
                  ("::: note {.a\t.b}" "{.a")))
    (should-not (carve-test--opener-attribute-p (car case) (cadr case) ":::"))))

(ert-deftest carve-test-opener-attributes-stay-on-the-opener-line ()
  "A brace left open on the opener paints no line below it (C2-I-028)."
  (dolist (src '("```js {k=test\nbody}\n```\n"
                 "```js {k=\"test\nbody\"}\n```\nafter\n"
                 "::: note {k=test\nbody}\n:::\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "body")
                 'carve-attribute-face))))

(ert-deftest carve-test-opener-attributes-inside-code-stay-code ()
  "A div opener inside a code block body is code, its braces included."
  (let ((face (carve-test--face-at "```\n::: note {.x}\n```\n" "{.x}")))
    (should (carve-test--face-includes face 'carve-code-face))
    (should-not (carve-test--face-includes face 'carve-attribute-face))))

(ert-deftest carve-test-unterminated-fence-opener-attributes ()
  "An unterminated fence at column zero still colors its attribute run."
  (should (carve-test--face-includes
           (carve-test--face-at "```js {.x}\nbody\n" "{.x}")
           'carve-attribute-face)))

(ert-deftest carve-test-colon-glue-needs-a-symbol ()
  "A colon before an inline attribute block attaches it only as a `:name:' end.
`:::{.x}' and `a::{.x}' are text with the braces in them (C2-B-119);
`:smile:{.x}' is a symbol with a class."
  (dolist (src '(":::{.x}\nbody\n:::\n" "a::{.x} b\n" "x :a:b:{.x}\n" "x:ok:{.x}\n"
                 ":ok-:{.x}\n" ":-:{.x}\n" "café:ok:{.x}\n" "\\:ok:{.x}\n"))
    (should-not (carve-test--face-includes
                 (carve-test--face-at src "{.x}")
                 'carve-attribute-face)))
  (dolist (src `("x :smile:{.x} b\n" "x :+1:{.x} b\n" ":ok:{.x}\n" "x::ok:{.x}\n"
                 ":a+:{.x}\n" ":+:{.x}\n" "\\\\:ok:{.x}\n"
                 ,(concat "a :" (make-string 300 ?a) ":{.x}\n")))
    (should (carve-test--face-includes
             (carve-test--face-at src "{.x}")
             'carve-attribute-face))))

(ert-deftest carve-test-rejected-attribute-block-keeps-an-inner-one ()
  "A real attributed span inside a rejected candidate keeps its face."
  (should (carve-test--face-includes
           (carve-test--face-at "\\{.x title=\"[text]{.inner}\"}\n" "{.inner}")
           'carve-attribute-face)))

(ert-deftest carve-test-attribute-line-takes-a-glued-run ()
  "An attribute line may hold a run of glued blocks (C2-B-093)."
  (dolist (search '("{.x}" "{:de}"))
    (should (carve-test--face-includes
             (carve-test--face-at "{.x}{:de}\npara\n" search)
             'carve-attribute-face))))

(ert-deftest carve-test-quoted-code-fence ()
  "A code fence inside a block quote is a fence (markup-carve/emacs-carve#104)."
  (let ((src "> ```js {.x}\n> ::: note {.y}\n> *b*\n> ```\n\nafter *b*\n"))
    (should (carve-test--face-includes (carve-test--face-at src "{.x}")
                                       'carve-attribute-face))
    (should (carve-test--face-includes (carve-test--face-at src "```js")
                                       'carve-code-face))
    (dolist (search '("::: note" "{.y}" "*b*\n>"))
      (let ((face (carve-test--face-at src search)))
        (should (carve-test--face-includes face 'carve-code-face))
        (should-not (carve-test--face-includes face 'carve-attribute-face))
        (should-not (carve-test--face-includes face 'carve-admonition-face))))
    (with-temp-buffer
      (insert src) (carve-mode) (font-lock-ensure)
      (goto-char (point-min)) (forward-line 1)
      (should (carve-test--face-includes (get-text-property (point) 'face)
                                         'carve-blockquote-face))
      (forward-line 2)
      (should (carve-test--face-includes (get-text-property (point) 'face)
                                         'carve-blockquote-face))
      (should (carve-test--face-includes (get-text-property (+ 2 (point)) 'face)
                                         'carve-code-face)))
    ;; Prose after the quote is live again.
    (with-temp-buffer
      (insert src) (carve-mode) (font-lock-ensure)
      (search-backward "*b*")
      (should (carve-test--face-includes (get-text-property (point) 'face)
                                         'carve-bold-face)))))

(ert-deftest carve-test-quoted-code-fence-edges ()
  "Quoted fences close, nest and refuse the way the engine reads them."
  ;; Prose right behind a quoted closer is prose.
  (should (carve-test--face-includes
           (carve-test--face-at "> ```js\n> code\n> ```\n> *b*\n" "*b*")
           'carve-bold-face))
  ;; Only the quote's own markers are quote markers; the rest is code.
  (should (carve-test--face-includes
           (carve-test--face-at "```\n> prompt\n```\n" "> prompt")
           'carve-code-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> ```\n> > text\n> ```\n" "> text")
           'carve-code-face))
  ;; A backtick behind the run makes the line no opener (C2-B-118).
  (dolist (src '("> ```hello``` *b*\n> *x*\n" "```hello``` *b*\n*x*\n"))
    (should (carve-test--face-includes (carve-test--face-at src "*x*")
                                       'carve-bold-face)))
  ;; The closer is read behind its own prefix, however that is indented.
  (should-not (carve-test--face-includes
               (carve-test--face-at "> ```js\n> code\n  > ```\n> *t*\n" "*t*")
               'carve-code-face))
  ;; A quote marker on a lazy line is text, and so is the fence behind it.
  (should-not (carve-test--face-includes
               (carve-test--face-at "text\n> ```js {.x}\n> body\n> ```\n" "{.x}")
               'carve-attribute-face)))

(ert-deftest carve-test-quoted-code-fence-review-shapes ()
  "Empty quoted fences, nested lazy markers and comment blocks."
  ;; A quote that ends right below its opener: no error, prose after it.
  (should (carve-test--face-includes
           (carve-test--face-at "> ```js\n\n*x*\n" "*x*") 'carve-bold-face))
  ;; A blank quote line opens the nested quote, and its fence.
  (should (carve-test--face-includes
           (carve-test--face-at
            "> outer\n>\n> > ```js {.x}\n> > code\n> > ```\n" "{.x}")
           'carve-attribute-face))
  ;; Under a list item or a refused fence line the marked line is lazy text.
  (dolist (src '("> - item\n> > ```js {.x}\n> > code\n> > ```\n"
                 "```hello``` *b*\n> ```js {.x}\n> foo\n> ```\n"))
    (should-not (carve-test--face-includes (carve-test--face-at src "{.x}")
                                           'carve-attribute-face)))
  ;; A fence inside a comment block is comment.
  (dolist (src '("%%%\n```js {.x}\nfoo\n```\n%%%\n"
                 "%%%\n> ```js {.x}\n> foo\n> ```\n%%%\n"))
    (should-not (carve-test--face-includes (carve-test--face-at src "{.x}")
                                           'carve-attribute-face))))

(ert-deftest carve-test-quoted-code-fence-third-review-shapes ()
  "Partial regions, implicit ends, list-hosted closers, marker-only lines."
  ;; A region that ends inside a quoted fence is widened to its closer.
  (with-temp-buffer
    (insert "> ```js {.x}\n> *b*\n> ```\n> *a*\n")
    (carve-mode)
    (font-lock-fontify-region 1 14)
    (goto-char (point-min))
    (search-forward "*b*")
    (should (carve-test--face-includes
             (get-text-property (1- (point)) 'face) 'carve-code-face)))
  ;; A comment closer at the start of a region is no opener.
  (let ((src "%%%\nfirst\n\nlast\n%%%\n\n```js {.x}\n*b*\n```\n"))
    (with-temp-buffer
      (insert src)
      (carve-mode)
      (font-lock-fontify-region (1+ (string-match "last" src)) (point-max))
      (goto-char (point-min))
      (search-forward "*b*")
      (should (carve-test--face-includes
               (get-text-property (1- (point)) 'face) 'carve-code-face))))
  ;; A run in a body the quote ends does not pair past the quote.
  (should (carve-test--face-includes
           (carve-test--face-at "> ```\n> a ``` x\n*b*\n" "*b*")
           'carve-bold-face))
  ;; An indented quoted fence line without a closer is no block.
  (should (carve-test--face-includes
           (carve-test--face-at "> - ```js {.x}\n>   x\n>   ```\n>   *b*\n" "*b*")
           'carve-bold-face))
  ;; A marker-only lazy line keeps the next marked line lazy.
  (should-not (carve-test--face-includes
               (carve-test--face-at "> a\n> >\n> > ```js {.x}\n> > x\n> > ```\n"
                                    "{.x}")
               'carve-attribute-face)))

(ert-deftest carve-test-quoted-code-fence-fourth-review-shapes ()
  "Region ends at a quote end, comment closers, long marker-only runs."
  (with-temp-buffer
    (insert "> ```js {.x}\n> *b*\n\n*a*\n")
    (carve-mode)
    (font-lock-fontify-region 1 14)
    (goto-char (point-min))
    (search-forward "*b*")
    (should (carve-test--face-includes
             (get-text-property (1- (point)) 'face) 'carve-code-face)))
  ;; A fence is skipped exactly where the comment face is painted.
  (let ((src "%%%\n```js {.x}\n*b*\n```\n%%%%\n"))
    (should (carve-test--face-includes (carve-test--face-at src "*b*")
                                       'font-lock-comment-face)))
  (should-not (carve-test--face-includes
               (carve-test--face-at
                "> first\n> >\n> > > ```js {.x}\n> > > body\n> > > ```\n" "{.x}")
               'carve-attribute-face))
  ;; A `%%%' inside a code body opens no comment.
  (should (carve-test--face-includes
           (carve-test--face-at
            "```\n%%%\n```\n\n%%%\n```js {.x}\n*b*\n```\n%%%\n" "*b*")
           'font-lock-comment-face))
  (should-not (carve-test--face-includes
               (carve-test--face-at
                ">  text\n> > ```js {.x}\n> > code\n> > ```\n" "{.x}")
               'carve-attribute-face))
  ;; A long run of marker-only lines is walked without recursion.
  (let ((src (concat (apply #'concat (make-list 1600 "> >\n"))
                     "> > ```js {.x}\n> > x\n> > ```\n")))
    (should (carve-test--face-at src "{.x}"))))

(ert-deftest carve-test-quoted-fence-cache-follows-the-quote-end ()
  "An edit on the line that ended a quote re-reads the fence above it."
  (with-temp-buffer
    (insert "> ```\n> x\nabc def ghi\n")
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward "abc")
    (should-not (carve--verbatim-region-at (point)))
    (beginning-of-line)
    (insert "> ")
    (search-forward "def")
    (should (carve--verbatim-region-at (point))))
  (with-temp-buffer
    (insert "> ```\n> x\n>abc def\n")
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward ">abc")
    (should-not (carve--verbatim-region-at (point)))
    (goto-char (1- (match-beginning 0)))
    (forward-char 2)
    (insert " ")
    (search-forward "def")
    (should (carve--verbatim-region-at (point)))))

(ert-deftest carve-test-quoted-code-fence-ends-with-its-quote ()
  "A line with fewer quote markers ends the quote and the fence in it."
  (let ((src "> ```\n> code\n\n*b*\n> ```\n"))
    (should-not (carve-test--face-includes (carve-test--face-at src "*b*")
                                           'carve-code-face)))
  (let ((src "> ```\n> *x*\n\n*b*\n"))
    (should (carve-test--face-includes (carve-test--face-at src "*x*")
                                       'carve-code-face))
    (should-not (carve-test--face-includes (carve-test--face-at src "*b*")
                                           'carve-code-face)))
  (let ((src "> ```\n> *x*"))
    (should (carve-test--face-includes (carve-test--face-at src "*x*")
                                       'carve-code-face)))
  (let ((src "> > ```\n> > *x*\n> > ```\n"))
    (should (carve-test--face-includes (carve-test--face-at src "*x*")
                                       'carve-code-face)))
  ;; The line that ends the quote can open the next fence itself.
  (let ((src "> ```\n> *x*\n```\n*y*\n```\n"))
    (should (carve-test--face-includes (carve-test--face-at src "*y*")
                                       'carve-code-face))))

(ert-deftest carve-test-div-inline-boundaries ()
  "Lazy div text stays code, but a real div interrupts a span (#112)."
  (dolist (div '("::: note {.y}" ":::note {.y}" ":::: note {.y}"))
    (let ((lazy (concat "text\n> ```\n> " div "\n> ```\n"))
          (active (concat "> ```a` {.x}\n> " div "\n*w*\n> ```\n")))
      (dolist (token '(":::" "note" "{.y}"))
        (should (eq (carve-test--face-at lazy token) 'carve-code-face)))
      (should (carve-test--face-includes
               (carve-test--face-at active "*w*") 'carve-bold-face)))))

(ert-deftest carve-test-div-attributes-with-backticks ()
  "A backtick in a real div title or value cannot take the attribute face."
  (dolist (src '("::: note \"a ` b\" {.y}\n" "> ::: note {key=\"a ` b\"}\n"))
    (should (eq (carve-test--face-at src "{") 'carve-attribute-face))))

(ert-deftest carve-test-div-after-continuation ()
  "Resume a real quote and preserve spans in lazy quoted text."
  (dolist (src '("> `start\ncontinued\n> ::: note {.x}\n> *body*\n> :::"
                 "::: note {data=\"[x](url)\"}\n"))
    (should (eq (carve-test--face-at src "{") 'carve-attribute-face)))
  (dolist (start '("text `start\n:::{.x}" "  text `start"))
    (let ((src (concat start "\n> ::: note {.y}\nend` *after*")))
      (should (carve-test--face-includes
               (carve-test--face-at src "*after*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-container-ownership ()
  "A fence follows the quote or item that opened it (#110)."
  (dolist (row '(("> ```\n> foo\n>  ```\n> *outside*" "foo" "*outside*")
                 ("> - ```js\n>   x\n>   ```\n> *b*" "x" "*b*")
                 (">   ```js {.x}\n> *b*" "*b*")
                 ("> first\ncontinued\n> ```js {.x}\n> *b*\n*outside*" "*b*" "*outside*")
                 ("> :: term\n> > ```js {.x}\n> > *code*\n> *outside*" "*code*" "*outside*")
                 ("```js\ncode\n  ```\n*x*" "code" "*x*")
                 ("> 1. ```js {.x}\n>    body\n> *outside*" "body" "*outside*")))
    (let ((src (car row)))
      (should (carve-test--face-includes
               (carve-test--face-at src (cadr row)) 'carve-code-face))
      (when (string-match-p "{.x}" src)
        (should (carve-test--face-includes
                 (carve-test--face-at src "{.x}") 'carve-attribute-face)))
      (when (nth 2 row)
        (should (carve-test--face-includes
                 (carve-test--face-at src (nth 2 row)) 'carve-bold-face))))))

(ert-deftest carve-test-comment-container-ownership ()
  "Comment bodies hide code and attributes until a bare closer (#111)."
  (dolist (close '("> %%%" "> %%%%" "%%%%"))
    (let ((src (concat "> %%%\n> ```js {.x}\n" close "\n> *outside*\n")))
      (dolist (token '("%%%" "```" "{.x}"))
        (should (eq (carve-test--face-at src token) 'font-lock-comment-face)))
      (should (carve-test--face-includes
               (carve-test--face-at src "*outside*") 'carve-bold-face))))
  (let ((src "> > %%%%\n> > %%%\n> > %%%% text\n> > *hidden*\n> > %%%%%\n"))
    (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))))

(ert-deftest carve-test-fence-item-continuations ()
  "Task labels, attributes and padding do not shift the body column."
  (dolist (prefix '("- [x] " "-  " "-{.red} " "- item\n\n  "))
    (let ((src (concat prefix "```js {.x}\n  *body*\n  a ``` x\n*outside*")))
      (should (eq (carve-test--face-at src "{.x}") 'carve-attribute-face))
      (should (eq (carve-test--face-at src "*body*") 'carve-code-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*outside*") 'carve-bold-face))))
  (dolist (src '("text\n- %%%\n  *b*\n*c*" "J. %%%\n   *b*"
                 "> > %%%\n> > hidden\n> %%%\n> *b*"
                 "> - item\n>\n>   ```\n>   code\n> *b*"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*b*") 'carve-bold-face))))

(ert-deftest carve-test-fence-marker-boundaries ()
  "Continuation ownership depends on the marker column (C2-B-025)."
  (dolist (src '("1. ```js\n *body*\n ```\n*out*"
                 "- item\n  text\n    %%%\n  *body*\n*out*"
                 "- item\n\n  > %%%\n  > *body*\n> *out*"
                 ":: term\n: description\n\n  ```\n  *body*\n*out*"
                 "[^n]: note\n\n  ```\n  *body*\n*out*"
                 "::: |\n%%%\n*body*\n:::\n*out*"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*out*") 'carve-bold-face))
    (should (carve-test--face-includes
             (carve-test--face-at src "*body*")
             (if (string-match-p "%%%" src) 'font-lock-comment-face 'carve-code-face))))
  (dolist (src '("text\n- item\n  %%%\n  *body*\n*out*\n%%%\n*visible*"
                 "> - item\n\n>   ```\n>   *body*\n> *out*\n>   ```\n> *visible*"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*visible*") 'carve-bold-face))))

(ert-deftest carve-test-fence-nested-prefixes ()
  "Validate each item and preserve quotes inside items."
  (dolist (prefix '("-  [x] " "- J. "))
    (should (carve-test--face-includes
             (carve-test--face-at (concat prefix "%%%\n       *body*\n*out*") "*body*")
             'carve-bold-face)))
  (dolist (prefix '("- [/] " "- [!] "))
    (should (eq (carve-test--face-at (concat prefix "%%%\n  *body*\n  %%%") "*body*")
                'font-lock-comment-face)))
  (dolist (run '("```" "%%%"))
    (should (carve-test--face-includes
             (carve-test--face-at (concat "- > " run "\n  > body\n  > " run) "> body")
             'carve-blockquote-face))))

(ert-deftest carve-test-fence-host-replay ()
  "Opaque payloads and lazy markers cannot start new containers."
  (dolist (src '("!``*bold*`` and *out*"
                 "- item\nlazy\n  %%%\n  *inside*\n*out*"
                 "%%%\n- not a list\n  %%%\n\n  %%%\n  *hidden*\n*also*\n%%%\n*out*"
                 "- - %%%\n   *in*\n  *out*"
                 ":::  |  \n%%%\n*hidden*\n:::\n*out*"
                 "::: |\n> %%%\n> *out*\n:::"
                 "a\n[^n]: hello\n  %%%\n  *in*\n*also*\n%%%\n*out*"
                 "    - %%%\n\t*out*\n*end*"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*out*") 'carve-bold-face))))

(ert-deftest carve-test-nested-fence-host-boundaries ()
  "A closer cannot start an inline span or a second opaque block."
  (dolist (src '("- > ```\n  > *body*\n  > ```\n*visible*"
                 "::: |\n  ```\n*body*\n:::\n\n*visible*"
                 "- - item\n\n    %%%\n    *body*\n  *visible*\n*out*"
                 "- - %%%\n\t*body*\n\t%%%\n  *visible*\n*out*"
                 "> first\n>   - %%%\n>     *visible*\n> *out*"
                 "- ::: |\n  %%%\n  *hidden*\n  :::\n  *visible*\n*out*"
                 "[^n]:\n\n  ```\n*body*\n  ```\n\n*visible*"
                 "-{.x}{.y} %%%\n  *hidden*\n  %%%\n\n*visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-host-replay-after-partial-fontification ()
  "Literal line-block examples cannot affect later comments."
  (dolist (src '("```\n::: |\n```\n\n- %%%\n  *hidden*\n*out*"
                 "---\ntitle: |\n  ::: |\n---\n\n- %%%\n  *hidden*\n*out*"
                 "- item\n  ::: |\n  stanza\n\n- %%%\n  *hidden*\n  %%%\n\n*out*"))
    (with-temp-buffer
      (insert src)
      (carve-mode)
      (font-lock-fontify-region 1 15)
      (font-lock-ensure)
      (goto-char (point-min))
      (search-forward "*hidden*")
      (should (eq (get-text-property (1- (point)) 'face) 'font-lock-comment-face)))))

(ert-deftest carve-test-line-block-backticks-stay-on-their-line ()
  "A line of verse cannot start a code fence."
  (should (carve-test--face-includes
           (carve-test--face-at "::: |\n  ```\n*body*\n:::\n\n*out*" "*body*")
           'carve-bold-face)))

(ert-deftest carve-test-fence-continuation-context ()
  "Host markers and lazy continuations survive paragraph boundaries."
  (dolist (src '("- item\n\n  text\nlazy\n  %%%\n  *hidden*\n*visible*"
                 "::: | {.x}\n%%%\n*hidden*\n:::\n*visible*"
                 "> ::: |\n> %%%\n> *hidden*\n> :::\n> *visible*"
                 "- > one\n  > %%%\n  > *hidden*\n*visible*"
                 "A.  [x] %%%\n   *hidden*\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (should (carve-test--face-includes
           (carve-test--face-at "> first\n> \n>   # Heading" "Heading")
           'carve-heading-face))
  (with-temp-buffer
    (insert (apply #'concat (make-list 100 "i) ")) "foo")
    (goto-char (point-min))
    (should-not (looking-at carve--comment-fence-re))
    (should-not (looking-at carve--verbatim-fence-re))))

(ert-deftest carve-test-fence-body-prefix-grammar ()
  "Compare valid body openers and marker-shaped prose."
  (dolist (src '("a. %%%\n  *body*\n  %%%\n*out*"
                 "- item\n# lazy\n  %%%\n  *body*\n*out*"
                 "- > item\n  > two\n  > %%%\n  > *body*\n%%%\n*out*"
                 "- > - item\n  >   %%%\n  >   *body*\n  > *out*"
                 ":: Term\n: %%%\n  *body*\n%%%\n*out*"
                 "[^n]: %%%\n  *body*\n%%%\n*out*"
                 "::: |{.x}\n%%%\n*body*\n:::\n*out*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*body*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*out*") 'carve-bold-face))))
  (dolist (src '("- first\n  2. %%%\n   *body*\n*out*"
                 "civil.  %%%\n   *body*\n*out*"
                 "1234567890. %%%\n *body*\n*out*"
                 "::: |\n> ```\n*body*\n:::\n*out*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*body*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-replay-context ()
  "Replay uses the same ownership and interruption rules as openers."
  (dolist (src '("- item\n  2. text\n    %%%\n  *body*\n  %%%\n*out*"
                 "a. one\nb. %%%\n  *body*\n  %%%\n*out*"
                 "- > ::: |\n  > %%%\n  > *body*\n  > :::\n  > *out*"
                 "- - inner\n-  %%%\n *body*\n*out*"
                 "-  [x] text\n  %%%\n  *body*\n*out*"
                 "::: |verse\n%%%\n*body*\n:::\n*out*"
                 "-{title=\"}\"} %%%\n  *body*\n*out*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*body*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*out*") 'carve-bold-face))))
  (dolist (src '("> [^n]: %%%\n>   *body*\n*out*"
                 "  item\n- %%%\n  *body*\n*out*"
                 "-{} %%%\n  *body*\n*out*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*body*") 'carve-bold-face)))))

(ert-deftest carve-test-lazy-fence-marker-context ()
  "A lazy marker stays prose until the paragraph ends."
  (dolist (src '("text\n- item\n- %%%\n  *body*\n*out*"
                 "- > one\n  > - %%%\n  >   *body*\n*out*"
                 ":: term\n: description\n- %%%\n  *body*\n*out*"
                 "[^n]: note\n- %%%\n  *body*\n*out*"
                 ".  . %%%\n      *body*\n*out*"
                 "::: |\n`code\nend` *body*\n:::"
                 "- ::: |\n  stanza\nlazy\n  %%%\n  *hidden*\n  :::\n  *body*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*body*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-paragraph-transitions ()
  "Distinguish a sibling definition from a lazy paragraph marker."
  (dolist (src '("> - item\nlazy\n>   %%%\n>   *hidden*\n> *visible*"
                 ":: term\n: first\n: %%%\n  *hidden*\n%%%\n*visible*"
                 "- %%%\n  hidden\n> %%%\n> *hidden*\n%%%\n*visible*"
                 "- - > first\n    > %%%\n    > *hidden*\n%%%\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("text\n> quote\n- %%%\n  *body*\n*out*"
                 "text\n---\n- %%%\n  *body*\n*out*"
                 "::: note\n[^a]: %%%\n  *body*\n:::\n*out*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*body*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-interruption-replay ()
  "Only block openers interrupt lazy prose during host reconstruction."
  (dolist (src '("> quote\n- %%%\n  *in*\n*out*"
                 "```foo```\n- %%%\n  *in*\n*out*"
                 "--- not metadata\n- %%%\n  *in*\n*out*"
                 "> prose\n> :: term\n> > %%%\n> > *in*\n> *out*"
                 "- item\n  2. next\n  3. %%%\n    *in*\n*out*"
                 "  ::: note\n[^a]: %%%\n  *in*\n:::\n*out*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*in*") 'carve-bold-face))))
  (dolist (prefix '(":: term\n: first" "[^n]: first"))
    (let ((src (concat prefix "\n  - text\n    %%%\n    *in*\n  *out*")))
      (should (eq (carve-test--face-at src "*in*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*out*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-after-opaque-or-quoted-block ()
  "A completed block ends the paragraph used to classify a later marker."
  (dolist (prefix '("---yaml\na: 1\n---\n" "> quote\n>\n"
                    "> quote\n> ```\n> code\n> ```\n"))
    (let ((src (concat prefix "- %%%\n  *hidden*\n  %%%\n\n*visible*")))
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("> - first\n- %%%\n  *visible*\n"
                 "# Heading\n  - %%%\n    *visible*\n*outside*"
                 "- [x] \n  %%%\n  *hidden*\n*visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (should (carve-test--face-includes
           (carve-test--face-at "- ::: note\n  text\n  :::\n\n---yaml\ntitle: example\n---" "title")
           'carve-frontmatter-face)))

(ert-deftest carve-test-fence-label-and-quote-boundaries ()
  "Label continuations and item boundaries govern apparent prefixes."
  (dolist (src '("- item\n>\n  ```\n  code\n*visible*"
                 "# Heading\n2. ```js {.x}\n   code\n   ```\n*visible*"
                 "> # Heading\n>   - %%%\n>     *visible*"
                 ":: term\n  - %%%\n    *visible*"
                 "- item\n\n  > quote\n> %%%\n> *visible*\n*outside*"
                 "[^ ]: %%%\n  *visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("> - ```\n>   code\n> > %%%\n> > *hidden*\n> *outside*"
                 "[^a\\]b]: %%%\n  *hidden*"))
    (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face)))
  (should (eq (carve-test--face-at "- %%%\n  hidden\n%% note\n  ```js\n  code\n*outside*"
                                   "*outside*") 'carve-code-face))
  (should (equal (carve-test--syntax-at "-{title=\"50%%\"} ```js {.x}\n  code\n*outside*" "%%")
                 (string-to-syntax "."))))

(ert-deftest carve-test-fence-host-after-lazy-quote ()
  "The active quote depth survives lines with fewer quote marks."
  (dolist (src '("- item\n\n%% note\n  %%%\n  *hidden*\n*outside*"
                 "- > item\n- %%%\n  *hidden*\n*outside*"
                 "# Heading\n- - %%%\n    *hidden*\n*outside*"
                 "# Heading\n- > %%%\n  > *hidden*\n*outside*"
                 "> > hi\n> lazy\n> > %%%\n> > *hidden*\n*outside*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*outside*") 'carve-bold-face))))
  (dolist (src '("- item\n[^n]: %%%\n  *visible*\n*out*"
                 "Ref[^n].\n\n[^n]: first\n> %%%\n> *visible*"
                 "> quote\nlazy\n> > %%%\n> > *visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-replay-after-container-changes ()
  "Replay explicit closers, nested quotes and ordinary prose in context."
  (dolist (src '("- ```\n  a\n  ```\n%% note\n  ```\n  code\n*visible*"
                 "- ::: note\n  text\n  - %%%\n    *visible*\n  :::"
                 "x\n\n---\n- %%%\n  *visible*"
                 "^ cap\n- %%%\n  *visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("- > quote\n  - %%%\n    *hidden*\n  *visible*"
                 "> - > text\n>   > %%%\n>   > *hidden*\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-structural-interruptions ()
  "Replay structural markers before settling the current item."
  (dolist (src '("- item\n\n  %%%\n  x\n+\n*hidden*\n  %%%\n*visible*"
                 "- item\n%% #region foo\n  %%%\n  body\n*hidden*\n%%%\n*visible*\n%% #endregion"
                 "> - item\n- next\n>   %%%\n>   *hidden*\n> *visible*"
                 "> quote\n> ***\n- %%%\n  *hidden*\n%%%\n*visible*"
                 "- ::: note\n  a\n- %%%\n  *hidden*\n%%%\n*visible*"
                 "- # Heading\n  > %%%\n  > *hidden*\n%%%\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("- > quote\n  2. %%%\n    *body*\n*after*"
                 ":: Term\n: a\n[^n]: %%%\n   *body*\n*after*"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*body*") 'carve-bold-face))))

(ert-deftest carve-test-fence-attachment-and-label-state ()
  "Attachments retain their item and a new term ends a description."
  (dolist (src '("# h\n  ::: |\n  ```\n  *verse*\n  :::\n\n*visible*"
                 ":: first\n: description\n:: second\n  %%%\n  hidden\nstill hidden\n%%%\n*visible*"
                 ":: term\n: %%%\n  hidden\n+\n*visible*"
                 "[^n]: %%%\n  hidden\n+\n*visible*"
                 "- item\n+\n```js\nx\n```\n  %%%\n  hidden\n*visible*"
                 "- > text\n>\n  %%%\n  hidden\n*visible*"
                 "- > quote\n[^b]: %%%\n  *visible*\n*after*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (with-temp-buffer
    (insert "- %%%\n  a\n+\n  body\n\n# hidden\n")
    (carve-mode)
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward "  body")
    (delete-region (- (point) 6) (- (point) 4))
    (should-not (carve--imenu-create-index))))

(ert-deftest carve-test-fence-quote-depth-and-verse ()
  "A quote marker beyond the active depth belongs to lazy prose."
  (dolist (src '("> quote\n> >\n- %%%\n  *visible*\n*out*"
                 "> quote\n>\nprose\n> %%%\n> *visible*\n*out*"
                 "- item\n+\n[^n]: %%%\n  *visible*\n*out*"
                 "> quote\n+\n> > ```js {.x}\n> > *body*\n*visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (let ((src "- ::: |\n  stanza\n  %%%\n  *body*\n*hidden*\n  %%%\n  :::\n*out*"))
    (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
    (should (carve-test--face-includes (carve-test--face-at src "*out*") 'carve-bold-face)))
  (should (carve-test--face-includes
           (carve-test--face-at "::: |\n  ::: note\n:::\n\n---yaml\n*body*\n---\n" "*body*")
           'carve-frontmatter-face)))

(ert-deftest carve-test-fence-host-edits-repaint-following-prose ()
  "Changing an earlier host invalidates already painted fence contents."
  (with-temp-buffer
    (insert "item\n\n  %%%\n  hidden\n*visible*")
    (carve-mode)
    (rename-buffer (generate-new-buffer-name "carve-jit-test"))
    (let ((noninteractive nil)) (font-lock-mode 1))
    (should (and font-lock-mode jit-lock-mode))
    (font-lock-ensure)
    (goto-char (point-min))
    (insert "- ")
    (font-lock-ensure)
    (search-forward "*visible*")
    (should (carve-test--face-includes
             (get-text-property (1- (point)) 'face) 'carve-bold-face))))

(ert-deftest carve-test-fence-host-inner-containers ()
  "Distinguish the nearest body from its outer item."
  (dolist (src '("- - %%%\n    body\n%% note\n  %%%\n  *hidden*\n*visible*"
                 "[^a]: first\n  - nested\n[^b]: %%%\n  *hidden*\n  %%%\n*visible*"
                 "> ::: |\n> stanza\n> %%%\n*hidden*\n> %%%\n> :::\n*visible*"
                 "- # Heading\n    - %%%\n      *hidden*\n*visible*"
                 "- ::: note\n  > %%%\n  > *hidden*\n  > %%%\n  :::\n\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("> ::: note\n> %%%\n> body\n+\n*visible*"
                 "*[AB]: term\n  - %%%\n    *visible*\n\nAB"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*visible*") 'carve-bold-face))))

(ert-deftest carve-test-jit-activates-fence-after-line-block-edit ()
  "Removing the line block sigil makes its backtick line a fence."
  (with-temp-buffer
    (rename-buffer (generate-new-buffer-name "carve-jit-verse"))
    (insert "::: |\nstanza\n\n  ```\n*body*\n:::\n\n*out*")
    (carve-mode)
    (let ((noninteractive nil)) (font-lock-mode 1))
    (should (and font-lock-mode jit-lock-mode))
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward "|")
    (delete-char -1)
    (font-lock-ensure)
    (search-forward "*body*")
    (should (carve-test--face-includes
             (get-text-property (1- (point)) 'face) 'carve-code-face))))

(ert-deftest carve-test-fence-persistent-body-kind ()
  "Preserve the container kind across opaque blocks and blank lines."
  (dolist (src '("```\n:: term\n```\n: %%%\n  *visible*"
                 "[^n]: note\n\n  %%%\n  hidden\n+\n*visible*"
                 "- +\n%%%\nhidden\n%%%\n  %%%\n  hidden again\n*visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '("- ::: |\n  stanza\n  %%%\n  first\n  %%%\n  %%%\n*hidden*\n  %%%\n  :::"
                 "    # Heading\n\t> %%%\n\t> *hidden*"))
    (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))))

(ert-deftest carve-test-fence-replay-independent-containers ()
  "A paragraph break leaves the owning div and item intact."
  (let ((src "> - %%%\n>   hidden\n+\n*hidden*\n%%%\n*visible*"))
    (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
    (should (carve-test--face-includes (carve-test--face-at src "*visible*") 'carve-bold-face)))
  (dolist (src '("> ::: note\n>\n> %%%\n> body\n+\n*visible*"
                 "- ::: |\n  %%%\n  first\n  %%%\n  %%%\n  second\n*visible*"
                 ":: term\n***\n: %%%\n  *visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-source-columns-and-stanzas ()
  "Count code points in marker prefixes and preserve verse boundaries."
  (dolist (src '("::: note\n- item\n\n  %%%\n  x\n+\n*hidden*\n  %%%\n*visible*\n:::"
                 ":: term\n: %%%\n  first\n%%%\n: %%%\n  *hidden*\n%%%\n*visible*"
                 "[^😀]: - %%%\n       *hidden*\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (should-not (eq (carve-test--face-at "- ::: |\n  x\n  %%%\n%% c\n %%%\nz\n" "z")
                  'font-lock-comment-face))
  (should-not (carve-test--syntax-at "::: |\n`code\ntext %% note\n:::" "%%")))

(ert-deftest carve-test-fence-nested-host-transitions ()
  "Carry only active containers across opaque regions."
  (dolist (src '("::: note\n- a\n  1. %%%\n     *hidden*\n %%%\n:::\n*visible*"
                 "[^n]: - %%%\n        hidden\n+\n*hidden*\n%%%\n*visible*"
                 "> :: term\n> : %%%\n>   first\n%%%\n> : %%%\n>   *hidden*\n%%%\n*visible*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (should (carve-test--face-includes
           (carve-test--face-at "- ::: |\n  stanza\n  %%%\n\n*visible*" "*visible*")
           'carve-bold-face))
  (should (eq (carve-test--face-at "- ::: |\n  stanza\n```\ncode\n```\n  ```js {.x}\n*body*"
                                   "{.x}") 'carve-attribute-face)))

(ert-deftest carve-test-fence-selected-owner ()
  "A dedent selects the outer item and its attachment rules."
  (dolist (src '("- a\n\n  :: t\n  : d\n- %%%\n  *hidden*\n*out*"
                 "- [x] :: A\n      : %%%\n        *hidden*\n*out*"
                 "-{.x} :: A\n      : %%%\n        *hidden*\n*out*"
                 "- :: t\n  : d\n  %%%\n  x\n+\n*hidden*\n%%%\n*out*"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face))
      (should (carve-test--face-includes
               (carve-test--face-at src "*out*") 'carve-bold-face))))
  (dolist (src '(":: t\n: d\n\n\n\n: %%%\n  *visible*"
                 "10. :: t\n      2. %%%\n         *visible*"
                 "> ::: |\n> stanza\n> %%%\n>\n*visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face)))))

(ert-deftest carve-test-fence-description-replay ()
  "Compare actual term columns and skip the complete opaque payload."
  (dolist (src '("- # Heading\n    - nested\n      %%%\n      hidden\n  *visible*"
                 "- item\n  [^n] text\n[^n]: %%%\n  *visible*"
                 ":: term\n: : %%%\n    *visible*"))
    (ert-info (src)
      (should (carve-test--face-includes
               (carve-test--face-at src "*visible*") 'carve-bold-face))))
  (dolist (src '(":: term\n: %%%\n  first\n\n\n\n  second\n%%%\n: %%%\n  *hidden*"
                 "-   :: A\n\t: %%%\n\t  *hidden*"
                 "> ::: |\n> stanza\n> %%%\n>\n> payload\n*hidden*\n> %%%\n> :::"))
    (ert-info (src)
      (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face)))))

(ert-deftest carve-test-fence-replay-intervening-blocks ()
  "An intervening block resets label state at the active quote depth."
  (dolist (src '("- a\n  :: t\n  : %%%\n    *visible*"
                 ":: term\n  ```\n  code\n  ```\n: %%%\n  *visible*"))
    (should (carve-test--face-includes
             (carve-test--face-at src "*visible*") 'carve-bold-face)))
  (dolist (src '("# Heading\n  %% #region part\n  - %%%\n    *hidden*"
                 "> \t:: A\n>   : %%%\n>     *hidden*"))
    (should (eq (carve-test--face-at src "*hidden*") 'font-lock-comment-face)))
  (should (eq (carve-test--face-at "- > ::: |\n- > text\n  > ```js\n  > *body*\n  > ```"
                                   "*body*") 'carve-code-face)))

(ert-deftest carve-test-description-and-div-replay-boundaries ()
  "Restore the innermost host across paragraph and opaque boundaries."
  (should (carve-test--face-includes
           (carve-test--face-at ":: term\n: first\n\n  second\n- %%%\n  *visible*"
                                "*visible*") 'carve-bold-face))
  (should (carve-test--face-includes
           (carve-test--face-at "- ::: note\n\n  text\n  - %%%\n    *visible*\n  :::"
                                "*visible*") 'carve-bold-face))
  (should (carve-test--face-includes
           (carve-test--face-at ":: term\n: ```\n  first\n\n\n\n  second\n  ```\n: %%%\n  *hidden*"
                                "*hidden*") 'font-lock-comment-face))
  (should (carve-test--face-includes
           (carve-test--face-at ":: term\n: first\n%% #region foo\n: %%%\n  *visible*"
                                "*visible*") 'carve-bold-face))
  (should (carve-test--face-includes
           (carve-test--face-at "1234567890. text\n- %%%\n  *visible*"
                                "*visible*") 'carve-bold-face))
  (should (carve-test--face-includes
           (carve-test--face-at "> - \t:: A\n>       : %%%\n>         *hidden*"
                                "*hidden*") 'font-lock-comment-face)))
