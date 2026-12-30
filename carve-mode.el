;;; carve-mode.el --- Major mode for Carve markup -*- lexical-binding: t; -*-

;; Author: markup-carve <https://github.com/markup-carve>
;; Assisted-by: Claude Code:claude-opus-5-5
;; Maintainer: markup-carve <https://github.com/markup-carve>
;; Version: 0.2.2
;; Package-Requires: ((emacs "27.1"))
;; Keywords: languages
;; URL: https://github.com/markup-carve/emacs-carve
;; SPDX-License-Identifier: MIT

;; Copyright (c) 2026 markup-carve

;; Permission is hereby granted, free of charge, to any person obtaining a copy
;; of this software and associated documentation files (the "Software"), to deal
;; in the Software without restriction, including without limitation the rights
;; to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
;; copies of the Software, and to permit persons to whom the Software is
;; furnished to do so, subject to the following conditions:

;; The above copyright notice and this permission notice shall be included in
;; all copies or substantial portions of the Software.

;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
;; IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
;; FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
;; AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
;; LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
;; OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;; SOFTWARE.

;;; Commentary:

;; Carve is a lightweight markup language for documents and the web
;; (see https://github.com/markup-carve/carve).
;; This package provides `carve-mode', a major mode that adds syntax
;; highlighting, a comment syntax, an imenu index of headings, outline support,
;; and an optional preview command for `.crv' files.
;;
;; The font-lock rules cover the core Carve 0.2 constructs: `=' and `#'
;; headings, the inline emphasis family (`/italic/', `*bold*', the braced
;; `{_underline_}', `{~strike~}' and `{=highlight=}', including superscript
;; `{^...^}' and subscript `{,...,}'), inline literals, inline and raw inline
;; code, links, autolinks, reference links and definitions, images,
;; cross-references, lists (bullet, ordered, task), definition lists,
;; blockquotes, caption lines, fenced and raw code blocks, `%%' and `{%..%}'
;; comments, fenced divs and admonitions, block-attribute lines, tables,
;; footnotes, math, frontmatter, mentions, tags, and CriticMarkup.
;;
;; Carve is a young language; some constructs (notably the word-boundary rules
;; for bare delimiters) are context sensitive and only approximated here.  See
;; the README for the known limitations.
;;
;; Quick start:
;;
;;   (require 'carve-mode)
;;
;; Files ending in `.crv' then open in `carve-mode'.

;;; Code:

(require 'cl-lib)
(require 'outline)
(require 'rx)
(require 'seq)
(require 'subr-x)

(defgroup carve nil
  "Major mode for editing Carve markup."
  :prefix "carve-"
  :group 'text
  :link '(url-link "https://github.com/markup-carve/emacs-carve"))

(defcustom carve-command "carve"
  "Name of (or path to) the Carve command-line tool.
Used by `carve-compile-region' and `carve-preview-buffer' when the
executable is found on variable `exec-path'.  These commands degrade gracefully
when the tool is absent, so the mode never hard-depends on it."
  :type 'string
  :group 'carve)

(defcustom carve-mode-hook nil
  "Hook run when entering `carve-mode'."
  :type 'hook
  :group 'carve)

(defcustom carve-fontify-code-blocks-natively t
  "When non-nil, fontify a fence body with its language's major mode.
The language is the first word of the info string, resolved through
`carve-code-lang-modes'.  A body whose language names no available mode
keeps the single `carve-code-face'."
  :type 'boolean
  :group 'carve)

(defcustom carve-code-lang-modes
  '(("js" . js-mode) ("javascript" . js-mode) ("mjs" . js-mode)
    ("cjs" . js-mode) ("jsx" . js-jsx-mode)
    ("ts" typescript-mode typescript-ts-mode)
    ("typescript" typescript-mode typescript-ts-mode)
    ("json" js-json-mode json-mode js-mode)
    ("sh" . sh-mode) ("bash" . sh-mode) ("zsh" . sh-mode)
    ("shell" . sh-mode) ("console" . sh-mode)
    ("py" . python-mode) ("python" . python-mode)
    ("rb" . ruby-mode) ("ruby" . ruby-mode)
    ("el" . emacs-lisp-mode) ("elisp" . emacs-lisp-mode)
    ("emacs-lisp" . emacs-lisp-mode)
    ("c" . c-mode) ("h" . c-mode) ("cpp" . c++-mode) ("c++" . c++-mode)
    ("cs" . csharp-mode) ("csharp" . csharp-mode)
    ("rs" . rust-mode) ("rust" . rust-mode)
    ("go" . go-mode) ("java" . java-mode) ("php" . php-mode)
    ("html" . mhtml-mode) ("xml" . nxml-mode) ("svg" . nxml-mode)
    ("css" . css-mode) ("scss" . scss-mode)
    ("yml" . yaml-mode) ("yaml" . yaml-mode) ("toml" . conf-toml-mode)
    ("ini" . conf-mode) ("sql" . sql-mode) ("diff" . diff-mode)
    ("patch" . diff-mode) ("make" . makefile-gmake-mode)
    ("makefile" . makefile-gmake-mode) ("tex" . latex-mode)
    ("latex" . latex-mode) ("md" . markdown-mode)
    ("markdown" . markdown-mode) ("carve" . carve-mode) ("crv" . carve-mode)
    ("csv" . carve-csv-mode) ("tsv" . carve-tsv-mode)
    ("math") ("text") ("txt") ("plain"))
  "Alist mapping a fence's language word to the major mode that fontifies it.
The value is a mode, a list of modes (the first defined one wins), or nil
to keep the plain code face.  A language not listed here tries
`LANG-mode'.  `major-mode-remap-alist' is honored, so remapping `js-mode'
to `js-ts-mode' there applies to fences too."
  :type '(alist :key-type string
                :value-type (choice (const :tag "Plain code face" nil)
                                    function (repeat function)))
  :group 'carve)

;;;; Faces

(defface carve-heading-face
  '((t :inherit (font-lock-function-name-face bold)))
  "Face for Carve ATX headings."
  :group 'carve)

(defface carve-bold-face
  '((t :inherit bold))
  "Face for `*bold*' text."
  :group 'carve)

(defface carve-italic-face
  '((t :inherit italic))
  "Face for `/italic/' text."
  :group 'carve)

(defface carve-bold-italic-face
  '((t :inherit (bold italic)))
  "Face for the combined `/*bold italic*/' spelling."
  :group 'carve)

(defface carve-underline-face
  '((t :inherit underline))
  "Face for `_underline_' text."
  :group 'carve)

(defface carve-strike-face
  '((t :strike-through t))
  "Face for `~strike~' text."
  :group 'carve)

(defface carve-highlight-face
  '((t :inherit highlight))
  "Face for `=highlight=' text."
  :group 'carve)

(defface carve-code-face
  '((t :inherit font-lock-constant-face))
  "Face for inline and fenced code."
  :group 'carve)

(defface carve-link-text-face
  '((t :inherit font-lock-string-face))
  "Face for link text and image alt text."
  :group 'carve)

(defface carve-url-face
  '((t :inherit link))
  "Face for link URLs, autolinks, and cross-references."
  :group 'carve)

(defface carve-markup-face
  '((t :inherit shadow))
  "Face for structural markup characters (markers, fences, delimiters)."
  :group 'carve)

(defface carve-list-marker-face
  '((t :inherit font-lock-builtin-face))
  "Face for list item markers."
  :group 'carve)

(defface carve-blockquote-face
  '((t :inherit carve-markup-face))
  "Face for block quote markers."
  :group 'carve)

(defface carve-attribute-face
  '((t :inherit font-lock-preprocessor-face))
  "Face for block-attribute lines and inline attribute blocks."
  :group 'carve)

(defface carve-admonition-face
  '((t :inherit (font-lock-keyword-face bold)))
  "Face for `:::' div and admonition fences."
  :group 'carve)

(defface carve-figure-group-face
  '((t :inherit (font-lock-function-name-face bold)))
  "Face for a bare `::: figure' composite-figure opener.
A composite figure is a different construct from the generic container
`carve-admonition-face' marks, not a flavor of it (PART 9 §4c), so it takes
its own face rather than sharing that one.  Only the OPENER carries it: the
closing fence is a bare `:::' line, and which container it closes is not
something a per-line rule can know, so it keeps `carve-admonition-face'."
  :group 'carve)

(defface carve-table-face
  '((t :inherit font-lock-type-face))
  "Face for table pipes and header markers."
  :group 'carve)

(defface carve-footnote-face
  '((t :inherit font-lock-variable-name-face))
  "Face for footnote references and definitions."
  :group 'carve)

(defface carve-math-face
  '((t :inherit (font-lock-constant-face italic)))
  "Face for inline and display math."
  :group 'carve)

(defface carve-frontmatter-face
  '((t :inherit font-lock-comment-face))
  "Face for frontmatter delimiters and body."
  :group 'carve)

(defface carve-mention-face
  '((t :inherit font-lock-keyword-face))
  "Face for `@mentions'."
  :group 'carve)

(defface carve-include-section-face
  '((t :inherit font-lock-constant-face))
  "Face for an include directive's `#section' selector."
  :group 'carve)

(defface carve-include-option-face
  '((t :inherit font-lock-variable-name-face))
  "Face for an include directive's option name."
  :group 'carve)

(defface carve-include-value-face
  '((t :inherit font-lock-string-face))
  "Face for an include directive's option value."
  :group 'carve)

(defface carve-include-face
  '((t :inherit font-lock-preprocessor-face))
  "Face for a reserved include directive, `{{ path }}'."
  :group 'carve)

(defface carve-snippet-face
  '((t :inherit font-lock-variable-name-face))
  "Face for a snippet name in a definition `{$name}:' or a use `{{ $name }}'."
  :group 'carve)

(defface carve-tag-face
  '((t :inherit font-lock-builtin-face))
  "Face for `#tags'."
  :group 'carve)

(defface carve-symbol-face
  '((t :inherit font-lock-constant-face))
  "Face for `:name:' symbol shortcodes."
  :group 'carve)

(defface carve-critic-face
  '((t :inherit font-lock-warning-face))
  "Face for CriticMarkup."
  :group 'carve)

(defface carve-typographic-face
  '((t :inherit font-lock-constant-face))
  "Face for the source spelling of a typographic replacement.
Covers the dash runs, the ellipsis, the arrows, the comparison operators
and the `(c)' family - every run the renderer replaces with a character
the author did not type."
  :group 'carve)


(defmacro carve--save-widened (&rest body)
  "Run BODY on the whole buffer, then restore point and restriction."
  (declare (indent 0) (debug t))
  `(save-excursion (save-restriction (widen) ,@body)))

(defconst carve--blank-line-re
  (rx line-start (zero-or-more (in " \t")) line-end)
  "Match a line with no content.")

;;;; Block context

;; A per-line regexp cannot see what a line continues, and two block rules
;; depend on it: a list marker or a `^ ' line does not interrupt a paragraph,
;; and a caption belongs to the block above it.  These helpers read the lines
;; above to answer that, the way the engine does.

(defconst carve--thematic-break-re
  (rx (zero-or-more (in " \t"))
      ;; Stars only, unspaced: `---' and `___' are text and `* * *' a nested
      ;; list in 0.2 (U-044, U-045).
      (>= 3 ?*)
      (zero-or-more (in " \t")) line-end)
  "A thematic break line.")

(defconst carve--list-marker-re
  (rx (or (in "-*")
          (seq (or (one-or-more digit) (one-or-more (in "ivxlcdmIVXLCDM"))
                   (in "a-zA-Z"))
               (in ".)"))
          ".")
      (* "{" (zero-or-more (not (in "}\n"))) "}"))
  "A list marker, with an optional glued attribute block (`-{.c} item').")

(defconst carve--quote-prefix-re
  (rx (zero-or-more (in " \t"))
      (one-or-more ">" (or " " line-end) (zero-or-more (in " \t"))))
  "One or more block quote markers at the start of a line.")

(defconst carve--language-item-rx
  '(seq ":" (opt (seq (one-or-more (in "a-zA-Z0-9"))
                      (zero-or-more (seq "-" (one-or-more (in "a-zA-Z0-9")))))))
  "The `rx' form of a language part `:tag' (C2-I-030).
The tag is empty or runs of letters and digits joined by single hyphens;
0.2 sets no length on a run.")

(eval-and-compile
  (defun carve--quoted-rx (q &optional stops)
    "Return the `rx' form of text quoted in Q on one line, with escapes.
STOPS is a string of characters that need an escape as well.
Runs of plain characters are matched as runs, so a long value does not
overflow the regexp stack."
    `(seq ,q (zero-or-more (not (in ,q "\\\n" ,(or stops ""))))
          (zero-or-more "\\" (not (in "\n"))
                        (zero-or-more (not (in ,q "\\\n" ,(or stops "")))))
          ,q))

  (defun carve--attribute-item-form (value-stops &optional quoted-stops)
    "Return the `rx' form of one attribute block part (C2-I-029 to C2-I-033).
VALUE-STOPS is a string of further characters an unquoted value stops at,
QUOTED-STOPS one of characters a quoted value has to escape."
    (let* ((name '(one-or-more (in "a-zA-Z0-9_-")))
           (key '(seq (in "a-zA-Z_") (zero-or-more (in "a-zA-Z0-9_-"))))
           ;; A bare key does not start with `_' (C2-I-031).
           (bare-key '(seq (in "a-zA-Z") (zero-or-more (in "a-zA-Z0-9_-"))))
           (quoted (lambda (q) (carve--quoted-rx q quoted-stops)))
           (value `(or ,(funcall quoted "\"") ,(funcall quoted "'")
                       (one-or-more (not (in " \t\"'\\|}\n" ,value-stops))))))
      `(or ,carve--language-item-rx
           (seq (in ".#") ,name)
           (seq ,key "=" ,value)
           ,bare-key))))

(defconst carve--attribute-item-rx (carve--attribute-item-form "")
  "The `rx' form of one part of an attribute block (C2-I-029 to C2-I-033).")

(defconst carve--attribute-block-rx
  ;; Spaces only and one line (C2-I-028): a tab or a line break inside the
  ;; braces makes it no attribute block.
  `(seq "{" (zero-or-more " ") ,carve--attribute-item-rx
        (zero-or-more (seq (one-or-more " ") ,carve--attribute-item-rx))
        (zero-or-more " ") "}")
  "The `rx' form of one valid attribute block (C2-I-028 to C2-I-034).")

(defconst carve--marker-attribute-re (rx-to-string carve--attribute-block-rx)
  "One valid attribute block glued to a marker.")

(defconst carve--fence-item-re
  (rx (or ": " (seq "[^" (+ (or (not (in "[]\\\n")) (seq "\\" not-newline))) "]: ")
          (seq (or (in "-*") "." (seq (** 1 9 digit) (in ".)"))
                   (seq (or (in "a-zA-Z") (** 2 9 (in "ivxlcdmIVXLCDM"))) (in ".)")))
               (* (regexp carve--marker-attribute-re)) " "
               (opt (opt " ") "[" (in ?\s ?x ?X ?_ ?/ ?! ?- ?> ??) "]" " "))))
  "Candidate body prefix, validated by `carve--valid-body-prefix-p'.")

(defconst carve--roman-marker-re
  (rx string-start (** 0 3 "m")
      (or "cm" "cd" (seq (opt "d") (** 0 3 "c")))
      (or "xc" "xl" (seq (opt "l") (** 0 3 "x")))
      (or "ix" "iv" (seq (opt "v") (** 0 3 "i"))) string-end)
  "Canonical Roman numerals (C2-B-036).")

(defun carve--valid-body-prefix-p (&optional replay)
  "Check marker spelling, task spacing and description context at point.
During REPLAY a padded task box still leaves an ordinary list item."
  (save-match-data
    (let ((case-fold-search nil))
      (cond
       ((looking-at "\\[\\^") (and (bolp) (not (looking-at "\\[\\^[ \t]*\\]"))
                                     (not (carve--inside-div-p))))
       ((looking-at ": ")
        (and (save-excursion
               (let ((marker (point)))
                 (beginning-of-line)
                 (skip-chars-forward " \t")
                 (while (looking-at "> ") (forward-char 2) (skip-chars-forward " \t"))
                 (= marker (point))))
             (carve--description-line-p)))
       ((looking-at (rx "." (* (regexp carve--marker-attribute-re)) (+ " ") ". ")) nil)
       ((looking-at (rx (group (+ (in "a-zA-Z"))) (group (in ".)"))))
        (let* ((word (match-string 1))
               (upper (equal word (upcase word)))
               (initial (and upper (equal (match-string 2) "."))))
          (and (or (= (length word) 1)
                   (and (or upper (equal word (downcase word)))
                        (string-match-p carve--roman-marker-re (downcase word))))
               (carve--task-spacing-p initial replay))))
       (t (carve--task-spacing-p nil replay))))))

(defun carve--task-spacing-p (initial replay)
  "Check spacing after an INITIAL or other marker, allowing text in REPLAY."
  (save-excursion
    (skip-chars-forward "^ {\n")
    (while (looking-at carve--marker-attribute-re) (goto-char (match-end 0)))
    (and (or (not initial) (looking-at "  "))
         (or replay (not (looking-at (concat (if initial "   " "  ")
                                             "\\[[ xX_/!>?-]\\] ")))))))

(defconst carve--fence-prefix-re
  (rx line-start (zero-or-more (in " \t"))
      (zero-or-more (or "> " (regexp carve--fence-item-re))
                    (zero-or-more (in " \t"))))
  "Quote and item prefixes leading to a possible fence.")

(defconst carve--comment-fence-re
  (rx (regexp carve--fence-prefix-re)
      (group "%%" (one-or-more "%"))
      (zero-or-more not-newline) line-end)
  "Match a line that opens or closes a `%%%\\=' comment fence.")

(defconst carve--verbatim-fence-re
  (rx (regexp carve--fence-prefix-re)
      (group (>= 3 ?`))
      (zero-or-more not-newline) line-end)
  "Match a line that opens a code, raw, or math fence.
Group 1 is the delimiter run.  A fence may stand inside a block quote,
behind its markers.  The same shape as the matcher in
`carve--fontify-fenced-blocks\\=', deliberately: the region protected here is
the region that matcher paints, and two spellings of one rule drift.")

(defun carve--quote-depth ()
  "Return the number of block quote markers that open the line at point."
  (save-excursion
    (save-match-data
      (beginning-of-line)
      (if (looking-at carve--quote-prefix-re)
          (let ((n 0))
            (mapc (lambda (c) (when (eq c ?>) (setq n (1+ n)))) (match-string 0))
            n)
        0))))

(defconst carve--nesting-limit 200
  "How many blocks may be open; an opener of one more is text (C2-B-190).")

(defun carve--nesting-room-p (levels)
  "Non-nil when LEVELS more blocks may open behind the quote markers here."
  (<= (+ (carve--quote-depth) levels) carve--nesting-limit))

(defun carve--quote-content-column (depth)
  "Return the column after DEPTH quote markers on the line at point.
Each marker takes the one space that follows it; more space is content."
  (save-excursion
    (beginning-of-line)
    (dotimes (_ depth)
      (skip-chars-forward " \t")
      (when (eq (char-after) ?>)
        (forward-char 1)
        (when (eq (char-after) ?\s) (forward-char 1))))
    (current-column)))

(defun carve--fence-line-opens-p ()
  "Non-nil when the fence-shaped line at point can open a fence.
The match data of `carve--verbatim-fence-re' is current and kept.  A
backtick after the run makes the line no opener (C2-B-118), and a quote
marker on a lazy line of the paragraph above is text, so the fence
behind it is no block either."
  (save-match-data
    (save-excursion
      (and (not (progn (goto-char (match-end 1))
                       (search-forward "`" (line-end-position) t)))
           (carve--active-prefix-p)))))

(defun carve--nested-quote-lazy-p ()
  "Non-nil when the inner quote markers at point continue text above.
Under a quote line holding paragraph text, a line with more markers is
a lazy line of that paragraph, and its extra markers are text.  So are
the lines behind at least as many markers that follow it, and a line of
markers only is lazy when its own markers are."
  (let ((depth (carve--quote-depth))
        (steps 0)
        result)
    (save-excursion
      (while (and (> depth 1) (< steps 200) (zerop (forward-line -1)))
        (setq steps (1+ steps))
        (let ((above (carve--quote-depth)))
          (move-to-column (carve--quote-content-column (min above depth)))
          (cond
           ;; Same text run: keep walking up.
           ((and (>= above depth) (not (looking-at "[ \t]*$"))))
           ;; Markers only: lazy when those markers are.
           ((and (> above 0) (looking-at "[ \t]*$"))
            (setq depth (if (> above 1) above 0)))
           ((zerop above) (setq depth 0))
           ;; Text, or an item or term line, whose text the marked line
           ;; continues.
           (t (skip-chars-forward " \t")
              (setq result
                    (cond
                     ((carve--item-holds-block-p) nil)
                     ((memq (carve--line-kind) '(text marker)) t)
                     ((looking-at "[ \t]*:: ") (carve--in-paragraph-p))
                     ((eq (carve--line-kind) 'block) nil)
                     (t (carve--paragraph-state))))
              (setq depth 0))))))
    result))

(defconst carve--plain-marker-line-re
  (rx (zero-or-more (in " \t"))
      (or (in "-*") "." (seq (one-or-more digit) (in ".)"))
          (seq (in "a-z") (in ".)")) (seq (in "A-Z") ")"))
      (zero-or-more "{" (zero-or-more (not (in "}\n"))) "}")
      (one-or-more " ") (not (in " \t\n")))
  "A line opening with a bullet, dot, digit or one-letter marker and content.")

(defconst carve--snippet-parts-rx
  '(zero-or-more (or (not (in "{}#\"'\n"))
                     (seq ?\" (zero-or-more (or (seq ?\\ not-newline)
                                                (not (in ?\" ?\\ ?\n))))
                          ?\")
                     (seq ?' (zero-or-more (or (seq ?\\ not-newline)
                                               (not (in ?' ?\\ ?\n))))
                          ?')))
  "The parts of a snippet marker or a glued block: no brace, no id.")

(defconst carve--snippet-definition-re
  (rx-to-string
   `(seq line-start
         (group "{")
         (group "$" (in "A-Za-z0-9_") (zero-or-more (in "A-Za-z0-9_-")))
         (group (opt " " ,carve--snippet-parts-rx) "}"
                (zero-or-more "{" ,carve--snippet-parts-rx "}")
                ":")
         " " (zero-or-more not-newline) (not (in " \t\n")))
   t)
  "A snippet definition `{$name}: value' (C2-B-236).
Column 0 only, and a marker holding an id defines nothing.")

(defconst carve--snippet-use-re
  (rx (group "{{") (one-or-more " ")
      (group "$" (in "A-Za-z0-9_") (zero-or-more (in "A-Za-z0-9_-")))
      (one-or-more " ") (group "}}"))
  "A snippet use `{{ $name }}': space pads only and no option.")

;; Name of an inline extension or a leaf extension line (C2-I-094).
(defconst carve--extension-name-re
  (rx (or (seq (in "a-zA-Z_") (zero-or-more (in "a-zA-Z0-9_-")) (in "a-zA-Z0-9"))
          (in "a-zA-Z"))))

(defconst carve--leaf-extension-body-re
  (rx (group "::" (regexp carve--extension-name-re) "[")
      (group (zero-or-more
              (or (not (in "[]\\\n"))
                  (seq "\\" not-newline)
                  (seq "[" (zero-or-more (or (not (in "[]\\\n")) (seq "\\" not-newline))) "]"))))
      (group "]")
      (group (zero-or-more "{" (zero-or-more (not (in "{}\n"))) "}"))
      (zero-or-more (in " \t")) line-end)
  "A leaf extension line after its indent and container prefixes.")

(defconst carve--table-row-tail-re
  (rx-to-string
   `(seq (opt (zero-or-more " ") (one-or-more ,carve--attribute-block-rx))
         (or (seq (zero-or-more (in " \t")) line-end)
             (seq (one-or-more " ") "%%" (zero-or-more (not (in "|\n"))) line-end))))
  "What may follow the last pipe of a table row (C2-B-166).")

(defconst carve--table-row-re
  (concat "|.*|" carve--table-row-tail-re)
  "A table row, with its row attributes and trailing comment.")

(defconst carve--block-line-re
  (rx (or (seq (or (** 1 6 ?=) (** 1 6 ?#)) (one-or-more " ") (not (in " \t\n")))
          (regexp carve--snippet-definition-re)
          (seq (zero-or-more (in " \t"))
               (or (seq (regexp carve--snippet-use-re) (zero-or-more (in " \t")) line-end)
                   (regexp carve--leaf-extension-body-re)
                   (seq ">" (or " " line-end))
                   (>= 3 ?`)
                   (>= 3 ?:)
                   (seq "::" (one-or-more " ") (not (in " \t\n")))
                   (regexp carve--table-row-re)
                   "%%"
                   (seq "{" (zero-or-more not-newline) "}" (zero-or-more (in " \t")) line-end)
                   (regexp carve--thematic-break-re)))
          ;; Indented it is text (C2-B-081).
          (seq (opt "*") "[" (opt "^") (one-or-more (not (in "]\n"))) "]: ")))
  "A line opening a block that ends a paragraph.")

(defconst carve--div-start-re
  (rx (>= 3 ?:) (or line-end (in " a-zA-Z0-9_-")))
  "A div delimiter followed by a valid first character (C2-B-119).")

(defconst carve--interrupter-line-re
  (rx (zero-or-more (in " \t"))
      (or (>= 3 ?`) (regexp carve--div-start-re) (>= 3 ?%)
          (regexp carve--table-row-re)
          (regexp carve--thematic-break-re)))
  "A line that ends the paragraph above it.
In 0.2 only fences, `:::', `%%%', table rows and breaks interrupt; a
heading, quote, attribute line, definition or term line directly under
text is a lazy line of the paragraph (U-001 to U-010).")

(defconst carve--marker-term-re
  (rx (zero-or-more (in " \t")) (regexp carve--list-marker-re) (one-or-more " ")
      "::" (one-or-more " "))
  "A list marker line whose item opens with a term.")

(defun carve--line-kind ()
  "Classify the line at point for the paragraph walk.
One of `blank', `block', `opener', `comment', `marker', `caption', `text'
or `indented'."
  (cond
   ((looking-at carve--blank-line-re) 'blank)
   ;; A backtick after the run makes the line no fence (C2-B-118).
   ((and (looking-at "[ \t]*```+")
         (save-excursion (goto-char (match-end 0))
                         (search-forward "`" (line-end-position) t)))
    'text)
   ((looking-at carve--interrupter-line-re) 'block)
   ((looking-at "[ \t]*:::") 'text)
   ;; A comment-only line renders nothing and does not end a paragraph.
   ((looking-at (rx (zero-or-more (in " \t")) "%%")) 'comment)
   ;; Behind a container marker a definition is text (C2-B-081).
   ((and (not (bolp)) (looking-at "\\*?\\[[^]\n]+\\]: ")) 'text)
   ((looking-at carve--block-line-re) 'opener)
   ((or (let ((case-fold-search nil)) (looking-at carve--plain-marker-line-re))
        (and (looking-at "[ \t]*[a-zA-Z]+[.)]")
             (save-excursion (skip-chars-forward " \t")
                             (carve--item-marker-at-point))))
    'marker)
   ((looking-at (rx (zero-or-more (in " \t")) "^" (one-or-more " ") (not (in " \t\n"))))
    'caption)
   ((looking-at (rx (in " \t"))) 'indented)
   (t 'text)))

(defun carve--in-paragraph-p (&optional outside)
  "Non-nil when the line at point continues a paragraph opened above it.
OUTSIDE is as `carve--paragraph-state' takes it."
  (eq (carve--paragraph-state outside) 'para))

(defvar-local carve--paragraph-last nil
  "The last states `carve--paragraph-state' found, as (TICK . TABLE).
TABLE maps a reading of the lines to (POS . SAVED), where the next line of a
fontified region goes on.")

(defun carve--paragraph-state (&optional outside)
  "Return `para', `list' or `term' when the line at point continues text.
`list' is the text of a list item, `term' that of a term or description,
`para' a paragraph, nil none of them.
A paragraph opens on an unindented text line and holds marker, caption and
block-opener lines; an interrupter, a region marker or a blank line ends it.
A marker after a list item, or after the item's lazy continuation, opens the
next item instead.  A line indented past the marker of the heading above is
text of that heading, and counts as `para'.
Inside a quote the walk reads the lines behind the same markers; with OUTSIDE
non-nil it reads the lines as they stand, which is how a quote line asks
whether it is a lazy line of the text above.  Without OUTSIDE a line of a line
block is `para'."
  (if (and (not outside) (carve--verse-line-p))
      'para
    (carve--read-paragraph-state outside)))

(defun carve--read-paragraph-state (outside)
  "Walk the lines above for `carve--paragraph-state', which explains OUTSIDE."
  (carve--save-widened
    (beginning-of-line)
    (let* ((prefix (and (not outside)
                        (looking-at carve--quote-prefix-re)
                        (rx-to-string
                         `(seq (= ,(carve--quote-depth) (* (in " \t")) "> ")
                               (* (in " \t"))))))
           (here (line-beginning-position))
           (inside (lambda ()
                     ;; The line's content starts after PREFIX; nil when the
                     ;; line has no content there.
                     (if prefix
                         (and (looking-at prefix)
                              (progn (goto-char (match-end 0))
                                     (not (eolp))))
                       (not (looking-at carve--blank-line-re)))))
           (key (list 'text prefix (and outside t)))
           (steps 0)
           (tick (buffer-chars-modified-tick))
           last state label saved resumed)
      (unless (eql tick (car carve--paragraph-last))
        (setq carve--paragraph-last (cons tick (make-hash-table :test 'equal))))
      (setq last (gethash key (cdr carve--paragraph-last)))
      (while (and (not (setq saved (or (and (eql (point) (car last)) (cdr last))
                                       (carve--cached-replay (point) key))))
                  (not (carve--outdented-from-verbatim-p))
                  (zerop (forward-line -1))
                  (save-excursion (funcall inside))
                  (not (carve--metadata-closer-p))))
      (cond
       (saved (setq state (car saved) label (cadr saved) resumed (nth 2 saved)))
       ((or (not (save-excursion (funcall inside))) (carve--metadata-closer-p))
        (forward-line 1)))
      (while (< (point) here)
        ;; Every line would make each edit clear as many records.
        (when (zerop (% (setq steps (1+ steps)) 100))
          (carve--cache-replay (point) key (list state label resumed)))
        (save-excursion
          (funcall inside)
          (unless (carve--heading-goes-on-p label)
            (setq label (and (not state) (carve--heading-column))
                  state
                  (pcase (carve--line-kind)
                    ((or 'blank 'block) nil)
                    ('opener (cond ((memq state '(para list term)) state)
                                   ((looking-at "[ \t]*:: ") 'term)))
                    ('comment (setq resumed (or state resumed))
                              (and (not (carve--region-marker-p)) state))
                    ('marker (cond ((eq state 'para) 'para)
                                   ((looking-at carve--marker-term-re) 'term)
                                   (t 'list)))
                    ;; Without a block above to describe it is text.
                    ('caption (or state resumed
                                  (unless (or outside (carve--caption-position-p t))
                                    'para)))
                    ('text (or state 'para))
                    ('indented (or state (and outside 'para)
                                   (and (not label)
                                        (or resumed (carve--indented-text))))))
                  ;; Only comment lines may stand between the two.
                  resumed (and (eq (carve--line-kind) 'comment) resumed))))
        (forward-line 1))
      (when (= (point) here)
        (puthash key (cons here (list state label resumed))
                 (cdr carve--paragraph-last)))
      (funcall inside)
      (cond ((carve--heading-goes-on-p label) 'para)
            ((and (not state) (not outside) (carve--lazy-below-quote-p)) 'para)
            (t state)))))

(defun carve--lazy-below-quote-p ()
  "Non-nil when this unquoted line continues the quoted text directly above."
  (save-excursion
    (beginning-of-line)
    (and (not (looking-at carve--quote-prefix-re))
         (save-excursion (and (zerop (forward-line -1))
                              (looking-at carve--quote-prefix-re)))
         (let ((state (carve--prior-host-state nil)))
           (and (eq (carve--replay-paragraph state) 'quote)
                ;; A marker left of the item around the quote ends that item.
                (not (and (carve--replay-bodies state)
                          (eq (carve--line-kind) 'marker))))))))

(defun carve--indented-text ()
  "Return `list' or `para' for the indented text line that opens a paragraph.
It is `list' when an item, a description or a footnote owns the line."
  (save-excursion
    (beginning-of-line)
    (let ((tab-width 4) (state (carve--prior-host-state nil)))
      (skip-chars-forward " \t")
      (if (carve--matching-body (carve--source-column)
                                (carve--replay-bodies state))
          'list
        'para))))

(defvar-local carve--verse-cache nil
  "The lines asked about so far, as (TICK OPENER . TABLE).
OPENER is non-nil when the buffer may open a line block at all, TABLE maps a
line start to the answer of `carve--read-verse-line' or to `other'.")

(defun carve--verse-line-p ()
  "Non-nil when the line at point is a line of text in a line block.
Such a line opens no block (C2-B-123).  The value is the number of quote
markers in front of the text."
  (let ((tick (buffer-chars-modified-tick)))
    (unless (eql tick (car carve--verse-cache))
      (setq carve--verse-cache
            (cons tick
                  (cons (carve--save-widened
                          (goto-char (point-min))
                          (re-search-forward ":::+[ \t]*|" nil t))
                        (make-hash-table))))))
  (and (cadr carve--verse-cache)
       (carve--save-widened
         (beginning-of-line)
         (let* ((table (cddr carve--verse-cache))
                (depth (or (gethash (point) table)
                           (puthash (point) (or (carve--read-verse-line) 'other)
                                    table))))
           (and (integerp depth) depth)))))

(defun carve--read-verse-line ()
  "Return the quote depth of the line block that has the line at point as text.
Return nil when no line block owns the line or when it ends there."
  (let* ((depth -1)
         (width (carve--ask-hosts (point) (lambda (state pad)
                                            (setq depth (1+ depth))
                                            (carve--line-block-width state pad)))))
    (and width
         (not (and (looking-at (rx (zero-or-more (in " \t>")) (group (>= 3 ?:))
                                   (zero-or-more (in " \t")) line-end))
                   (>= (length (match-string 1)) width)))
         depth)))

(defun carve--search-outside-verse (re limit)
  "Search for RE before LIMIT on a line that is no line of a line block."
  (let (found)
    (while (and (not found) (re-search-forward re limit t))
      (setq found (save-match-data
                    (save-excursion
                      (goto-char (match-beginning 0))
                      (not (carve--verse-line-p))))))
    found))

(defun carve--outdented-from-verbatim-p ()
  "Non-nil when the line at point follows the fence of an item, outdented."
  (and (not (memq (char-after) '(?\s ?\t)))
       (not (bobp))
       (let ((above (line-beginning-position 0)))
         (and (memq (char-after above) '(?\s ?\t))
              (progn (carve--verbatim-scan (point))
                     (or (carve--opaque-start above)
                         (carve--implicit-end-p above)))))))

(defun carve--content-column ()
  "Return the column of the text at or after point, behind any quote marker."
  (save-excursion
    (skip-chars-forward " \t")
    (let ((column (carve--source-column)))
      (skip-chars-backward " \t")
      (if (eq (char-before) ?>)
          (- column (carve--source-column) 1)
        column))))

(defun carve--heading-column ()
  "Return the column of the heading marker that opens the content at point."
  (save-excursion
    (skip-chars-forward " \t")
    (and (looking-at (rx (or (** 1 6 ?=) (** 1 6 ?#)) (one-or-more " ")
                         (not (in " \t\n"))))
         (carve--content-column))))

(defun carve--heading-goes-on-p (label)
  "Non-nil when the line at point is text of a heading marked at column LABEL.
That is a line indented past the marker (C2-B-154), or a comment."
  (and label
       (save-excursion
         (let ((kind (carve--line-kind)))
           (skip-chars-forward " \t")
           (and (or (> (carve--content-column) label) (eq kind 'comment))
                (not (eq kind 'block))
                (not (carve--region-marker-p))
                ;; An indented heading may stand in a list item, where a
                ;; marker below it opens another item.
                (not (and (eq kind 'marker) (> label 0))))))))

(defun carve--letter-or-number-p (char &optional mark)
  "Non-nil when CHAR is a Unicode letter or number, or a mark with MARK."
  (memq (get-char-code-property (or char ?\s) 'general-category)
        (if mark '(Lu Ll Lt Lm Lo Nd Nl No Mn Mc Me)
          '(Lu Ll Lt Lm Lo Nd Nl No))))

(defun carve--escaped-p (pos)
  "Non-nil when an odd number of backslashes stands before POS."
  (save-excursion
    (goto-char pos)
    (= 1 (% (abs (skip-chars-backward "\\\\")) 2))))

(defconst carve--cross-reference-re
  (rx "</#" (one-or-more (not (in "> \t\n"))) ">")
  "A cross-reference, or the same text when its id has no target (C2-I-096).")

(defun carve--in-cross-reference-p ()
  "Non-nil when point is in the id of a cross-reference."
  (save-excursion
    (let ((here (1+ (point))))
      ;; An id holds no blank; a longer one than this is not looked for.
      (skip-chars-backward "^> \t\n" (max (point-min) (- here 200)))
      (and (search-forward "</#" here t)
           (progn (goto-char (match-beginning 0))
                  (not (carve--escaped-p (point))))
           (looking-at-p carve--cross-reference-re)))))

(defun carve--name-end (sigil)
  "Return the end of the name behind SIGIL at point, or nil when it is text."
  (save-excursion
    (let ((beg (point)))
      (and (not (carve--letter-or-number-p (char-before)))
           (not (carve--escaped-p beg))
           (not (carve--in-cross-reference-p))
           ;; The whole run has to end at a word edge (C2-I-092).
           (looking-at (concat sigil "[a-zA-Z0-9_.-]+"))
           (not (carve--letter-or-number-p (char-after (match-end 0)) t))
           (looking-at (concat sigil "[a-zA-Z0-9_-]+\\(?:\\.[a-zA-Z0-9_-]+\\)*"))
           (string-match-p "[a-zA-Z]" (match-string 0))
           (progn (goto-char (match-end 0))
                  (skip-chars-backward ".-")
                  (point))))))

(defun carve--fontify-name (sigil limit)
  "Search for a mention or tag with SIGIL between point and LIMIT."
  (let (found)
    (while (and (not found) (search-forward sigil limit t))
      (let* ((beg (1- (point)))
             (end (save-excursion (goto-char beg) (carve--name-end sigil))))
        (when end
          (goto-char end)
          (set-match-data (list beg end beg end))
          (setq found t))))
    found))

(defun carve--fontify-cross-reference (limit)
  "Search for a cross-reference between point and LIMIT.
A pipe in the id is the label syntax of other languages, which is text."
  (let (found)
    (while (and (not found)
                (re-search-forward carve--cross-reference-re limit t))
      (setq found (not (or (string-match-p "|" (match-string 0))
                           (carve--escaped-p (match-beginning 0))))))
    found))

(defun carve--start-inner-quotes ()
  "Move to the inner quote markers in group 1 and return where they end.
Markers past the nesting limit and those in the text of a line block are text."
  (let ((beg (match-beginning 1)) (end (match-end 1))
        (depth (save-match-data (or (carve--verse-line-p) carve--nesting-limit))))
    (if (< depth 2)
        ;; Font lock never searches an empty range, so leave none on the line.
        (goto-char (line-end-position))
      (goto-char beg)
      (save-excursion
        (or (and (re-search-forward ">\\(?: \\|$\\)" end t depth)
                 (match-beginning 0))
            end)))))

(defun carve--fontify-block-opener (re limit &optional outside)
  "Search for RE before LIMIT on a line that opens a block.
A heading, quote, attribute line, definition or term line directly under
paragraph or item text is text in 0.2 (U-001 to U-010).  OUTSIDE is passed
to `carve--paragraph-state'."
  (let (found)
    (while (and (not found) (re-search-forward re limit t))
      (let ((data (match-data)))
        (unless (or (save-excursion (carve--paragraph-state outside))
                    (let ((depth (carve--verse-line-p)))
                      (and depth (not (and outside (> depth 0)))))
                    (not (or outside (carve--nesting-room-p 0))))
          (setq found t))
        (set-match-data data)))
    found))

(defconst carve--leaf-extension-re
  (rx line-start (opt (regexp carve--quote-prefix-re)) (zero-or-more (in " \t"))
      (regexp carve--leaf-extension-body-re))
  "A leaf extension line `::name[label]{attrs}' (C2-B-238).")

(defun carve--fontify-inline-extension (re limit)
  "Search for RE before LIMIT where an inline extension opens.
The colon must not stand right behind another colon unless that one is
escaped (C2-I-129)."
  (let (found)
    (while (and (not found) (re-search-forward re limit t))
      (let ((data (match-data)))
        (save-excursion
          (goto-char (match-beginning 0))
          (unless (and (eq (char-before) ?:)
                       (progn (backward-char)
                              (zerop (% (skip-chars-backward "\\\\") 2))))
            (setq found t)))
        (set-match-data data)))
    found))

(defvar-local carve--item-marker-last nil
  "The last answer of `carve--item-marker-at-point', as (KEY . ANSWER).")

(defun carve--item-marker-at-point ()
  "Return the parts of the list marker at point, or nil when there is none.
See `carve--read-item-marker'.  A line asks twice in a row for its marker."
  (let ((key (list (point) (buffer-chars-modified-tick) (point-min))))
    (unless (equal key (car carve--item-marker-last))
      (setq carve--item-marker-last (cons key (carve--read-item-marker))))
    (cdr carve--item-marker-last)))

(defun carve--read-item-marker ()
  "Read the list marker at point into its parts, nil when there is none.
They are (MARKER-END ATTRIBUTES-END BOX CONTENT), where BOX is the task box as
\(BEG . END) or nil and CONTENT the position behind the marker's space or the
box.  A marker needs content on its line."
  (save-match-data
    (when (and (looking-at "[-*.]\\|[0-9a-zA-Z]+[.)]")
               (looking-at carve--fence-item-re)
               (carve--valid-body-prefix-p t))
      (let* ((beg (point))
             (end (match-end 0))
             (boxed (and (eq (char-before (1- end)) ?\])
                         (carve--valid-body-prefix-p)
                         (save-excursion
                           (goto-char end)
                           (looking-at "[ \t]*[^ \t\n]"))))
             marker attributes)
        (skip-chars-forward "^ {" end)
        (setq marker (point))
        (while (looking-at carve--marker-attribute-re) (goto-char (match-end 0)))
        (setq attributes (point))
        (prog1 (and (looking-at " [ \t]*[^ \t\n]")
                    (list marker attributes
                          (and boxed (cons (- end 4) (1- end)))
                          (if boxed (1- end) (1+ attributes))))
          (goto-char beg))))))

(defconst carve--item-line-re
  (rx line-start (zero-or-more (in " \t"))
      (zero-or-more ">" " " (zero-or-more (in " \t")))
      (group (in "-*.0-9a-zA-Z")))
  "The start of a line that may open a list item, after its quote markers.")

(defvar-local carve--item-line-cache nil
  "The item lines looked at so far, as (TICK . TABLE).
TABLE maps a line start to the list (MARKER) or, for a text line, to (nil).")

(defun carve--item-interrupts-p (marker)
  "Non-nil when the list MARKER on this line may follow the line above.
Below the text of an item an ordered list starts with its first number only."
  (save-excursion
    (goto-char marker)
    (or (bolp)
        (looking-at (rx (or (in "-*.") (seq (or (seq (* "0") "1") (in "aAiI"))
                                            (in ".)")))))
        (save-match-data
          (if (save-excursion (beginning-of-line) (looking-at "[ \t]*>"))
              (carve--active-prefix-p t)
            (let* ((tab-width 4) (column (carve--source-column)))
              (carve--ordered-interruption-p
               (save-excursion (carve--prior-host-state nil)) column)))))))

(defun carve--item-line-p ()
  "Return the position of the marker that opens an item on this line, or nil.
A list marker does not interrupt a paragraph: below a text line it is text."
  (save-excursion
    (beginning-of-line)
    (when (looking-at carve--item-line-re)
      (let ((marker (match-beginning 1))
            (tick (buffer-chars-modified-tick)))
        (unless (eql tick (car carve--item-line-cache))
          (setq carve--item-line-cache (cons tick (make-hash-table))))
        (car (or (gethash (point) (cdr carve--item-line-cache))
                 (puthash (point)
                          (list (and (save-excursion
                                       (goto-char marker)
                                       (carve--item-marker-at-point))
                                     (not (looking-at carve--thematic-break-re))
                                     (not (carve--in-paragraph-p))
                                     ;; The list and its item.
                                     (carve--nesting-room-p 2)
                                     (carve--item-interrupts-p marker)
                                     marker))
                          (cdr carve--item-line-cache))))))))

(defun carve--fontify-item-line (limit)
  "Search for a line that opens a list item between point and LIMIT.
Group 1 runs from its first marker to the end of the line."
  (let (found)
    (while (and (not found) (re-search-forward carve--item-line-re limit t))
      (let ((marker (carve--item-line-p)) (end (line-end-position)))
        (when marker
          (set-match-data (list marker end marker end))
          (setq found t))
        (goto-char end)))
    found))

(defun carve--item-part-data (groups end)
  "Set the match data to GROUPS, a list of (NUMBER BEG END), and move to END."
  (let ((data (make-list 18 nil)))
    (dolist (group groups)
      (setf (nth (* 2 (1- (car group))) data) (nth 1 group)
            (nth (1+ (* 2 (1- (car group)))) data) (nth 2 group)))
    (set-match-data (append (list (point) end) data))
    (goto-char end)
    t))

(defun carve--fontify-item-part (limit)
  "Search for the next marker of an item line between point and LIMIT.
An item may start with a block, as in `- - a\\=', `- = H\\=' or `> - > a\\='.
The groups are 1 a list marker, 2 attributes, 3 and 5 markup, 4 a quote
marker, 6 heading text, 7 a div fence, 8 its name and 9 a label."
  (skip-chars-forward " \t" limit)
  (let ((beg (point)) (item (carve--item-marker-at-point))
        (part (lambda (number group)
                (list number (match-beginning group) (match-end group)))))
    (cond
     ((>= beg limit) nil)
     ((not (or item (memq (char-after) '(?> ?= ?# ?: ?*)))) nil)
     (item
      (pcase-let ((`(,marker ,attributes ,box ,content) item))
        (carve--item-part-data
         `((1 ,beg ,marker)
           ,@(and (> attributes marker) `((2 ,marker ,attributes)))
           ,@(and box `((3 ,(car box) ,(cdr box)))))
         content)))
     ((looking-at (rx (group ">") (or " " line-end)))
      (carve--item-part-data (list (funcall part 4 1)) (match-end 0)))
     ((looking-at (rx (group (or (** 1 6 ?=) (** 1 6 ?#))) (one-or-more " ")
                      (group (not (in " \t\n")) (zero-or-more not-newline))))
      (carve--item-part-data (list (funcall part 3 1) (funcall part 6 2)) limit))
     ((looking-at (rx (or (seq (group "::") (one-or-more " ") (not (in " \t\n")))
                          (seq (group (>= 3 ?*)) (zero-or-more (in " \t")) line-end))))
      (carve--item-part-data (list (funcall part 3 (if (match-end 1) 1 2))) limit))
     ((looking-at (rx (group (>= 3 ?:))
                      (or (seq (one-or-more " ") (group (in ">|\\"))
                               (zero-or-more (in " \t")) line-end)
                          (seq (zero-or-more " ")
                               (group (one-or-more (in "a-zA-Z0-9_-"))))
                          (seq (zero-or-more " ") line-end)
                          " ")))
      (carve--item-part-data
       (cons (funcall part 7 1)
             (cond ((match-end 2) (list (funcall part 8 2)))
                   ((match-end 3) (list (funcall part 8 3)))))
       limit))
     ((looking-at carve--leaf-extension-body-re)
      (carve--item-part-data (list (funcall part 3 1) (funcall part 9 2)
                                   (funcall part 5 3) (funcall part 2 4))
                             limit)))))

(defun carve--item-holds-block-p ()
  "Non-nil when a block that takes no lazy line stands behind the marker here."
  (save-excursion
    (let (item)
      (while (when-let* ((marker (carve--item-marker-at-point)))
               (goto-char (nth 3 marker))
               (skip-chars-forward " \t")
               (setq item t)))
      (and item
           (or (eq (carve--line-kind) 'block)
               (carve--heading-column)
               (looking-at carve--leaf-extension-body-re))))))

(defconst carve--body-line-re
  (rx line-start
      (or (seq (zero-or-more (in " \t")) (zero-or-more ">" " " (zero-or-more (in " \t")))
               ":" (one-or-more " "))
          (seq "[^" (one-or-more (not (in "]\n"))) "]:" (one-or-more " ")))
      (not (in " \t\n")))
  "A line that may open a description or a footnote with content.")

(defun carve--body-line-content ()
  "Return the start of the description or footnote content on this line.
Return nil when the line opens neither."
  (save-excursion
    (beginning-of-line)
    (save-match-data
      (when (looking-at carve--body-line-re)
        (let ((content (1- (match-end 0))))
          (and (if (eq (char-after) ?\[)
                   (carve--definition-line-p)
                 (and (carve--description-line-p)
                      (not (memq (carve--paragraph-state) '(para list)))))
               content))))))

(defun carve--definition-line-p ()
  "Non-nil when a definition may stand on this line, which has no indentation.
In a container or directly under text its line is text (C2-B-081)."
  (save-excursion
    (carve--verbatim-scan (point))
    (and (not (carve--inside-div-p))
         (not (carve--paragraph-state)))))

(defun carve--fontify-body-line (limit)
  "Search for a description or footnote with content between point and LIMIT.
Group 1 is that content."
  (let (found)
    (while (and (not found) (re-search-forward carve--body-line-re limit t))
      (let ((content (carve--body-line-content)) (end (line-end-position)))
        (when content
          (set-match-data (list content end content end))
          (setq found t))
        (goto-char end)))
    found))

(defun carve--fontify-definition (re limit)
  "Search for RE, a definition at the start of a line, before LIMIT."
  (let (found)
    (while (and (not found) (re-search-forward re limit t))
      (setq found (save-match-data
                    (save-excursion (goto-char (match-beginning 0))
                                    (carve--definition-line-p)))))
    found))

(defun carve--fontify-footnote-reference (limit)
  "Search for a footnote reference between point and LIMIT.
A label that looks like a definition gets no face where none can stand, even
if the engine links it to a definition elsewhere."
  (let (found)
    (while (and (not found)
                (re-search-forward (rx (group "[^" (one-or-more (not (in "]\n"))) "]"))
                                   limit t))
      (setq found
            (save-match-data
              (or (not (looking-at-p ": "))
                  (string-match-p
                   "[^ \t>]" (buffer-substring-no-properties
                              (line-beginning-position) (match-beginning 0)))))))
    found))

(defun carve--item-table-start ()
  "Return the first pipe when this line has a table row behind a block marker."
  ;; Most item lines hold no pipe, and that is quick to see.
  (let ((pos (and (save-excursion (search-forward "|" (line-end-position) t))
                  (or (carve--item-line-p) (carve--body-line-content)))))
    (when pos
      (save-excursion
        (goto-char pos)
        (let (item)
          (while (cond
                  ((setq item (carve--item-marker-at-point))
                   (goto-char (nth 3 item)))
                  ((looking-at "> ") (forward-char 2)))
            (skip-chars-forward " \t")))
        (and (looking-at carve--table-row-re) (point))))))

(defconst carve--caption-host-re
  (rx line-start (zero-or-more (in " \t"))
      (or (regexp carve--table-row-re)
          (seq "+" (zero-or-more not-newline) "|")
          (seq (>= 3 ?`))
          (seq ">" (or " " line-end) (zero-or-more not-newline))
          (seq "!" "[" (zero-or-more not-newline))
          (seq "$$`" (zero-or-more not-newline))
          (>= 3 ?:))
      (zero-or-more (in " \t")) line-end)
  "Regexp for a line that ends a block taking a caption.
That is a table row, a fence, a quote, an image or display math line, or a
container fence.")

(defun carve--fontify-caption (limit)
  "Search for a caption marker between point and LIMIT.
A `^ ' line is a caption directly below a block that takes one; after a
blank line it is prose (U-063).  After a heading, a paragraph, a list item
or at the start of the document it is prose too."
  (catch 'caption
    (while (re-search-forward
            (rx line-start (zero-or-more (in " \t"))
                (group "^") (one-or-more " ")
                (not (in " \t\n")))
            limit t)
      (let ((data (match-data)))
        (when (save-excursion
                (beginning-of-line)
                (and (not (carve--verse-line-p))
                     (zerop (forward-line -1))
                     (looking-at carve--caption-host-re)))
          (set-match-data data)
          (throw 'caption t))))
    nil))

;;;; Verbatim regions

(defconst carve--attribute-line-re
  (rx-to-string
   `(seq line-start (zero-or-more (in " \t"))
         (group (one-or-more ,carve--attribute-block-rx))
         (zero-or-more (in " \t")) line-end))
  "Match a block-attribute line, a run of glued blocks (C2-B-093).")

(defconst carve--attribute-run-re
  (rx-to-string `(one-or-more ,carve--attribute-block-rx) t)
  "A run of glued valid attribute blocks.")

(defconst carve--opener-attribute-parts
  (let ((title (carve--quoted-rx "\""))
        (label '(seq "[" (zero-or-more (not (in "]\n"))) "]")))
    (list title label
          `(seq (group (one-or-more ,carve--attribute-block-rx))
                (zero-or-more (in " \t")) line-end)))
  "The `rx' forms of an opener's title, label and attribute run (C2-B-254).")

(defconst carve--code-opener-attribute-re
  (pcase-let ((`(,title ,label ,run) carve--opener-attribute-parts))
    (rx-to-string
     `(seq (regexp ,carve--fence-prefix-re) (>= 3 ?`) (opt " ")
           (or (seq (or (seq (one-or-more (in "a-zA-Z0-9#+./_-"))
                             (opt (one-or-more " ") ,title))
                        ,title)
                    (opt (one-or-more " ") ,label)
                    (zero-or-more " "))
               (seq ,label (zero-or-more " "))
               "")
           ,run)))
  "Match a code fence opener that ends in an attribute run, the run as group 1.
The run is the last part of the opener and every part before it must be a
real one (C2-B-254): a brace behind further words is no attribute run.
With no part before it, the run is glued to the fence or behind one space
\(C2-B-122).  A raw fence takes none (C2-B-105); its caller checks that.")

(defconst carve--div-opener-attribute-re
  (pcase-let ((`(,title ,label ,run) carve--opener-attribute-parts))
    (rx-to-string
     `(seq line-start (zero-or-more (in " \t"))
           (zero-or-more ">" " " (zero-or-more (in " \t")))
           (>= 3 ?:)
           (or (seq (or (seq (zero-or-more " ") (one-or-more (in "a-zA-Z0-9_-"))
                             (opt (one-or-more " ") ,title))
                        (seq (one-or-more " ") ,title))
                    (opt (one-or-more " ") ,label)
                    (zero-or-more " "))
               (seq (one-or-more " ") ,label (zero-or-more " "))
               (one-or-more " "))
           ,run)))
  "Match a div opener that ends in an attribute run, the run as group 1.
A sigil div takes no attributes (C2-B-122) and `:::{.x}' is text
\(C2-B-119), so with no part before it the run stands behind a space.")

(defconst carve--div-tail-re
  (pcase-let ((`(,title ,label ,_) carve--opener-attribute-parts))
    (rx-to-string
     `(seq (>= 3 ?:)
           (or (seq (zero-or-more " ") (one-or-more (in "a-zA-Z0-9_-"))
                    (opt (one-or-more " ") (group-n 1 ,title)))
               (seq (one-or-more " ") (group-n 1 ,title))
               "")
           (opt (one-or-more " ") (group-n 2 ,label)))
     t))
  "Match a div opener up to its label: group 1 the title, group 2 the label.")

(defun carve--fontify-div-tail (limit)
  "Search for a div opener with a title or a label between point and LIMIT."
  (let (found)
    (while (and (not found)
                (re-search-forward
                 (rx (or line-start (in " \t")) (group ":::")) limit t))
      (goto-char (match-beginning 1))
      (let ((end (line-end-position)))
        (if (and (looking-at carve--div-tail-re)
                 (or (match-end 1) (match-end 2))
                 (eq (get-text-property (point) 'face) 'carve-admonition-face))
            (setq found t))
        (goto-char end)))
    found))

(defconst carve--metadata-opener-re
  (rx line-start "---" (opt " ") (one-or-more (in "a-zA-Z0-9"))
      (zero-or-more (in " \t")) line-end)
  "Match a typed metadata opener such as `---yaml' (C2-B-164).")

(defconst carve--metadata-closer-re
  (rx line-start "---" (zero-or-more (in " \t")) line-end)
  "Match the line that closes a metadata block (C2-B-162).")

;; Fence bodies and `%%%' comment bodies are not Carve.  Several readers need
;; to know whether a position sits inside one - imenu, outline, fill and the
;; two region extenders - and the answer depends on every fence above it, so
;; the scan is cached and kept valid up to the first change.

(defvar-local carve--verbatim-cache nil
  "Verbatim regions found so far, as a list of (BEG . END), last first.")

(defvar-local carve--verbatim-scanned nil
  "Position up to which `carve--verbatim-cache' is complete.")

(defvar-local carve--verbatim-open nil
  "Opener of the unterminated column-zero block that ends the scan, or nil.")

(defvar-local carve--open-divs nil
  "Open column-zero divs as a list of (POS . LENGTHS), last first.
LENGTHS are the colon runs of the divs open below the line at POS.")

(defun carve--attachment-change-start (beg)
  "Include a preceding plus whose target may change at BEG."
  (carve--save-widened
    (goto-char beg)
    (beginning-of-line)
    (let ((start (point)))
      (while (and (zerop (forward-line -1))
                  (looking-at "[ \t]*%%\\(?:[^%]\\|$\\)")))
      (if (looking-at (rx "+" (* (in " \t")) line-end)) (point) start))))

(defvar-local carve--table-change nil
  "The first position changed since the rows above it were last looked at.")

(defun carve--verbatim-invalidate (beg _end _len)
  "Drop the cached verbatim regions at or after BEG."
  (setq carve--table-change (min beg (or carve--table-change beg)))
  ;; A deletion at the end of the buffer leaves no text to refontify.
  (when (and font-lock-mode (= beg (point-max)) (> beg (point-min)))
    (font-lock-flush (1- beg) beg))
  (when carve--verbatim-scanned
    (setq beg (carve--attachment-change-start beg)
          carve--verbatim-open nil)
    (when (and font-lock-mode (< beg carve--verbatim-scanned))
      (carve--save-widened (font-lock-flush beg (point-max))))
    ;; A region a quote ended implicitly stops at the newline before the
    ;; edited line, and that line decides whether the quote still ends there.
    (while (and carve--verbatim-cache
                (>= (cdar carve--verbatim-cache)
                    (1- (carve--save-widened (goto-char beg)
                                             (line-beginning-position)))))
      (pop carve--verbatim-cache))
    ;; Resume on the line AFTER the last kept region: its end is the end of
    ;; the closing fence line, and rescanning that line would read the closer
    ;; as a new opener.
    (setq carve--verbatim-scanned
          (min carve--verbatim-scanned
               (if carve--verbatim-cache
                   (carve--save-widened
                     (goto-char (cdar carve--verbatim-cache))
                     (forward-line 1)
                     (point))
                 1)))
    (carve--forget-divs)))

(defun carve--forget-divs ()
  "Drop the div state from `carve--verbatim-scanned' on."
  (while (and carve--open-divs
              (>= (caar carve--open-divs) carve--verbatim-scanned))
    (pop carve--open-divs)))

(defun carve--inside-div-p ()
  "Return non-nil if a div is open immediately before this line."
  (let ((pos (line-beginning-position)))
    (cdr (seq-find (lambda (entry) (< (car entry) pos)) carve--open-divs))))

(defun carve--scan-div ()
  "Record the `:::' line at point in `carve--open-divs'.
A bare run closes the innermost div it is long enough for (C2-B-125)."
  (when (looking-at (rx (group (>= 3 ?:)) (zero-or-more (in " \t"))
                        (opt (group (not (in " \t\n"))))))
    (let* ((len (length (match-string 1)))
           (open (cdar carve--open-divs))
           (rest (and (not (match-beginning 2))
                      (seq-drop-while (lambda (n) (> n len)) open))))
      (cond
       (rest (push (cons (point) (cdr rest)) carve--open-divs))
       ((or (not (match-beginning 2)) (string-match-p "[ A-Za-z0-9_-]" (string (char-after (match-end 1)))))
        (push (cons (point) (cons len open)) carve--open-divs))))))

(defun carve--pending-attributes-above-p ()
  "Non-nil when attribute lines that bind downwards stand directly above point.
Directly under the text of a paragraph, an item, a quote or a note such a
line is text itself."
  (save-excursion
    (let (attributes)
      (while (and (zerop (forward-line -1))
                  (looking-at carve--attribute-line-re))
        (setq attributes t))
      (and attributes
           (or (looking-at carve--attribute-line-re)
               (not (or (eq (carve--line-kind) 'indented)
                        (looking-at (rx (zero-or-more (in " \t"))
                                        (or (seq (one-or-more ">" (zero-or-more " "))
                                                 (not (in "> \t\n")))
                                            "[^")))
                        (progn (forward-line 1)
                               (carve--paragraph-state t)))))))))

(defun carve--metadata-opens-p ()
  "Non-nil when the line at point opens a metadata block.
On line 1 the format token is optional.  Below it the token is required, no
div may be open, and a blank line or pending attribute lines must stand
directly above (C2-B-232, C2-B-233)."
  (or (and (bobp) (looking-at carve--metadata-closer-re))
      (and (looking-at carve--metadata-opener-re)
           (or (bobp)
               (and (null (cdar carve--open-divs))
                    (or (save-excursion (forward-line -1)
                                        (looking-at carve--blank-line-re))
                        (carve--pending-attributes-above-p)))))))

(defun carve--metadata-end ()
  "End of the metadata block the line at point opens, or nil."
  (when (and (eq (char-after) ?-) (looking-at "---"))
    (carve--verbatim-scan (1+ (point)))
    (cdr (assq (point) carve--verbatim-cache))))

(defun carve--metadata-closer-p ()
  "Non-nil when the line at point closes a metadata block."
  (when (and (eq (char-after) ?-)
             (save-match-data (looking-at carve--metadata-closer-re)))
    (carve--verbatim-scan (1+ (point)))
    (let ((region (rassq (line-end-position) carve--verbatim-cache)))
      (and region (eq (char-after (car region)) ?-)))))

(defun carve--verbatim-scan (pos)
  "Make `carve--verbatim-cache' complete up to POS."
  (unless carve--verbatim-scanned
    (setq carve--verbatim-scanned 1
          carve--verbatim-cache nil
          carve--open-divs nil
          carve--verbatim-open nil))
  (when (< carve--verbatim-scanned pos)
    (carve--save-widened
      (save-match-data
        (goto-char carve--verbatim-scanned)
        (beginning-of-line)
        (while (and (< (point) pos) (not (eobp)))
          ;; The paragraph walk below asks for the lines read so far.
          (setq carve--verbatim-scanned (point))
          (cond
           ((carve--metadata-opens-p)
            (let ((beg (point)))
              (forward-line 1)
              ;; Without a closer the block runs to the end of the buffer.
              (if (re-search-forward carve--metadata-closer-re nil t)
                  (push (cons beg (point)) carve--verbatim-cache)
                (push (cons beg (point-max)) carve--verbatim-cache)
                (setq carve--verbatim-open beg)
                (goto-char (point-max)))
              (carve--record-opaque beg (point))))
           ((looking-at "[ \t]*:::")
            (skip-chars-forward " \t")
            (let ((width (carve--owning-line-block (point))))
              (unless (or (carve--fence-host (point))
                          (and width (not (looking-at
                                           (concat (make-string width ?:) ":*[ \t]*$")))))
                (carve--scan-div))))
           ((or (and (looking-at carve--verbatim-fence-re)
                     (carve--fence-line-opens-p))
                (and (looking-at carve--comment-fence-re)
                     (save-match-data (carve--active-prefix-p))))
            (let ((beg (point))
                  (end (carve--fence-end (match-beginning 1) (match-string 1))))
              (push (cons beg (cdr end)) carve--verbatim-cache)
              (when (= (car end) (point-max))
                (setq carve--verbatim-open beg))
              (goto-char (cdr end)))))
          (forward-line 1))
        (setq carve--verbatim-scanned (max pos (min (point) (point-max))))))))

(defun carve--verbatim-region-at (pos)
  "Return the (BEG . END) verbatim region holding POS, or nil."
  (carve--verbatim-scan (1+ pos))
  (let ((region (seq-find (lambda (r) (<= (car r) pos)) carve--verbatim-cache)))
    (and region (< pos (cdr region)) region)))

;;;; Filling

;; THE DEFAULT PARAGRAPH IS "EVERYTHING BETWEEN BLANK LINES", and M-q on that
;; joins a heading into the text below it, a list into one line and a table
;; into one row.  Every block opener starts a paragraph here, the single-line
;; blocks separate, and a quote is filled inside its own markers.

(defconst carve--paragraph-separate
  (concat "[ \t\f]*$\\|" carve--block-line-re)
  "Lines that belong to no fillable paragraph.")

(defconst carve--paragraph-start
  (concat carve--paragraph-separate
          "\\|[ \t]*" carve--list-marker-re " "
          "\\|[ \t]*\\^ \\|[ \t]*: \\|[ \t]*>")
  "Lines that start a fillable paragraph or separate paragraphs.")

(defun carve--adaptive-fill ()
  "The fill prefix for the line at point: quote markers, then indentation.
A list, description or caption marker counts as indentation of its own width."
  (when (looking-at (concat "\\(?:" carve--quote-prefix-re "\\)?[ \t]*"
                            "\\(?:\\(?:" carve--list-marker-re "\\|[:^]\\) +\\)?"))
    (match-string 0)))

(defun carve--fill-content (&optional markers)
  "Move to the content of this line, behind its quote markers.
With MARKERS non-nil move behind the item markers as well."
  (beginning-of-line)
  (when (looking-at (if markers carve--fence-prefix-re carve--quote-prefix-re))
    (goto-char (match-end 0)))
  (skip-chars-forward " \t"))

(defvar-local carve--table-continuation-cache nil
  "The `+\\=' rows looked at so far, as (TICK . TABLE).
TABLE maps a line start to (HOST) of the first table row, or to nil.")

(defun carve--table-continuation-p ()
  "Non-nil when the line at point is a table continuation row (C2-B-175).
Comment lines may stand between it and the table."
  (carve--save-widened
    (let ((row (rx "+" (zero-or-more not-newline) "|" (zero-or-more (in " \t"))
                   line-end))
          (tab-width 4)
          (tick (buffer-chars-modified-tick))
          (depth (carve--quote-depth))
          (known 'none)
          lines)
      (unless (eq tick (car carve--table-continuation-cache))
        (setq carve--table-continuation-cache (cons tick (make-hash-table))))
      (carve--fill-content)
      (when (looking-at row)
        (while (eq known 'none)
          (let* ((start (line-beginning-position))
                 (more (looking-at row))
                 (note (looking-at "%%\\(?:[^%]\\|$\\)")))
            (cond
             ((not (or more note))
              ;; The first row may follow the marker of its item.
              (carve--fill-content t)
              (setq known (and (eq (char-after) ?|)
                               (carve--table-row-end)
                               (list (carve--fence-host (point))))))
             ;; A comment may stand outside the quote.
             ((funcall (if note #'< #'/=) depth (carve--quote-depth))
              (setq known nil))
             (more
              (setq known (gethash start (cdr carve--table-continuation-cache)
                                   'none))
              (when (eq known 'none)
                (push start lines)
                (unless (carve--table-closing-pipe "[ \t]*$")
                  (setq known nil)))))
            (when (eq known 'none)
              (if (zerop (forward-line -1))
                  (carve--fill-content)
                (setq known nil)))))
        ;; From the row down: a line that leaves its container ends the table.
        (dolist (line lines)
          (goto-char line)
          (setq known (and known
                           (carve--enter-host (car known))
                           (looking-at "[ \t]*\\+")
                           known))
          (puthash line known (cdr carve--table-continuation-cache)))
        (and known t)))))

(defun carve--heading-text-p ()
  "Non-nil when the line at point opens or continues a heading.
A heading runs on over lines indented past its marker (C2-B-154)."
  (save-excursion
    (beginning-of-line)
    (let ((opener (rx (or (** 1 6 ?=) (** 1 6 ?#)) (one-or-more " ")
                      (not (in " \t\n"))))
          (indent most-positive-fixnum)
          (depth (carve--quote-depth))
          (quote-column most-positive-fixnum)
          (more t)
          item heading)
      (while more
        (let ((above (carve--quote-depth)))
          ;; An indented `>' below a heading is text of the heading.
          (when (< above depth) (setq indent quote-column depth above))
          (when (> above depth) (setq more nil))
          (setq quote-column (min quote-column (current-indentation))))
        (carve--fill-content)
        (let ((column (current-column))
              (start (point)))
          (carve--fill-content t)
          (cond
           ((or (looking-at ">?$") (not more)) (setq more nil))
           ((and (looking-at opener) (< (current-column) indent)
                 ;; Else it may continue a heading above.
                 (or (> (point) start) (not (carve--paragraph-state))))
            (setq more nil
                  heading (or (= (point) start) (not item))))
           ((or (looking-at carve--interrupter-line-re) (bobp)) (setq more nil))
           (t (setq item (or item (> (point) start))
                    indent (min indent column)
                    more (and (> column 0) (zerop (forward-line -1))))))))
      heading)))

(defun carve--attachment-plus-p ()
  "Non-nil when the line at point is a `+' that attaches the block below it.
It stands at column 0 below an item or a quote (C2-B-240 to C2-B-245)."
  (save-excursion
    (beginning-of-line)
    (and (carve--fence-attachment-p)
         (or (save-excursion (forward-line -1)
                             (looking-at carve--quote-prefix-re))
             (let ((state (carve--prior-host-state nil)))
               (or (eq (carve--replay-paragraph state) 'quote)
                   (seq-some (lambda (body) (eq (carve--body-kind body) 'item))
                             (carve--replay-bodies state))))))))

(defun carve--fill-line-fixed-p ()
  "Non-nil when the line at point stays a line of its own when filling."
  (save-excursion
    (beginning-of-line)
    (or (save-excursion (carve--fill-content) (eolp))
        (carve--verbatim-region-at (point))
        (carve--heading-text-p)
        (carve--table-continuation-p)
        (carve--attachment-plus-p)
        (progn (carve--fill-content t)
               (looking-at (if (= (point) (save-excursion (back-to-indentation)
                                                          (point)))
                               carve--table-row-re
                             carve--paragraph-separate))))))

(defconst carve--hard-lines-opener-re ":::+ +[|\\]"
  "The opener of a line block or a local hard-break container.")

(defun carve--fill-hard-lines-p ()
  "Non-nil inside a line block or a local hard-break container."
  ;; Reading the containers replays the lines above, so look for one first.
  (and (save-excursion (re-search-backward carve--hard-lines-opener-re nil t))
       (carve--ask-hosts
        (point)
        (lambda (state pad)
          (let ((lazy (carve--fill-lazy-line-p state pad)))
            (or (carve--line-block-width state pad)
                (and lazy (carve--replay-width state))
                (seq-some (lambda (div)
                            (and (cdar div)
                                 (or lazy
                                     (null (cdr div))
                                     (>= pad (carve--body-column (cdr div))))))
                          (carve--replay-divs state))))))))

(defun carve--fill-lazy-line-p (state pad)
  "Non-nil when the text at point, at PAD, continues the paragraph in STATE."
  (and (not (memq (carve--replay-paragraph state) '(nil div label)))
       (pcase (carve--line-kind)
         ((or 'text 'opener 'caption) t)
         ('marker (carve--lazy-body-marker-p state pad)))))

(defun carve--fill-first-line (beg line)
  "Return the start of the text in the lines from BEG, at most LINE.
The first line may be the block above the text."
  (carve--save-widened
    (goto-char beg)
    (carve--fill-content)
    (when (and (< beg line)
               (or (eolp) (progn (unless (looking-back ">[ \t]*" beg)
                                   (goto-char beg))
                                 (looking-at carve--paragraph-separate))))
      (goto-char beg)
      (forward-line 1)
      (setq beg (point))))
  beg)

(defun carve--fill-lines ()
  "Return (BEG . END) of the paragraph lines around the line at point."
  (save-excursion
    (beginning-of-line)
    (let ((depth (carve--quote-depth)) (line (point)) beg)
      (cl-flet ((opens-p () (or (carve--fill-line-fixed-p)
                                (/= depth (carve--quote-depth))))
                (starts-p () (save-excursion
                               (unless (zerop depth) (carve--fill-content))
                               (looking-at carve--paragraph-start))))
        (save-excursion
          (while (and (not (starts-p)) (zerop (forward-line -1))
                      (or (not (opens-p)) (progn (forward-line 1) nil))))
          (setq beg (point)))
        (while (and (zerop (forward-line 1)) (not (eobp))
                    (not (opens-p)) (not (starts-p))))
        (cons (carve--fill-first-line beg line) (point))))))

(defun carve--fill-text (beg end)
  "Return (TOP . BOTTOM) of the text whose markup decides on BEG to END.
Filling stops at a line that looks like a block, but where that line is text
a code span or link runs on over it."
  (let ((top beg) (bottom end))
    (save-excursion
      (cl-flet ((text-p () (and (not (eobp)) (carve--in-paragraph-p)))
                (inside-p () (save-excursion
                               (carve--fill-content)
                               (not (or (eolp) (eq (carve--line-kind) 'block))))))
        (goto-char beg)
        ;; `text-p' reads the lines above, so ask for one first.
        (when (and (save-excursion (and (zerop (forward-line -1)) (inside-p)))
                   (text-p))
          (while (and (zerop (forward-line -1)) (inside-p)
                      (progn (setq top (point))
                             (or (not (carve--fill-line-fixed-p)) (text-p))))))
        (goto-char end)
        (when (and (bolp) (inside-p) (text-p))
          (while (and (not (eobp)) (inside-p))
            (forward-line 1)
            (setq bottom (point))))))
    (cons top bottom)))

(defvar carve--fill-last-markup nil
  "The last value of `carve--fill-markup' as (TOP BOTTOM . VALUE), or t.
Nil outside of `carve--fill-region-lines', where no line changes in between.")

(defun carve--fill-markup (beg end)
  "Return `carve--fill-scan' of the text around the lines from BEG to END."
  (carve--save-widened
    (let ((last carve--fill-last-markup))
      (if (and (consp last) (<= (car last) beg end (cadr last)))
          (cddr last)
        (pcase-let* ((`(,top . ,bottom) (carve--fill-text beg end))
                     (markup (carve--fill-scan top bottom)))
          (when last
            (setq carve--fill-last-markup `(,top ,bottom . ,markup)))
          markup)))))

(defun carve--fill-scan (beg end)
  "Read the inline markup between BEG and END for filling.
Return (BREAKS COMMENTS . SPANS): the line starts where the text must not be
joined, the starts of the lines holding a comment, and the (BEG . END) runs
whose blanks are content or syntax."
  (let ((open 0) breaks comments spans unclosed)
    (save-excursion
      (goto-char beg)
      (while (re-search-forward "[][\\`{%]" end t)
        (let ((pos (1- (point))) stop)
          (pcase (char-before)
            (?\\ (if (looking-at "[ \t]*\n")
                     (push (match-end 0) breaks)
                   (setq stop (min end (1+ (point))))))
            (?` (skip-chars-forward "`" end)
                (let* ((len (- (point) pos))
                       (close (carve--closing-backtick-run (point) end len)))
                  (setq stop (and close (+ close len)))))
            (?\[ (setq open (1+ open)))
            (?\] (setq stop (carve--link-tail-end (point) end))
                 (if (> open 0)
                     (setq open (1- open))
                   ;; The label may start above BEG, or this is text: keep the
                   ;; blanks, and read on for a comment.
                   (when stop (push (cons pos stop) spans))
                   (setq stop nil)))
            (?{ (let ((closer (cdr (assq (char-after) '((?% . "%}") (?# . "#}"))))))
                  (cond
                   ((save-excursion (goto-char pos)
                                    (looking-at carve--marker-attribute-re))
                    (if (memq (char-before pos) '(nil ?\s ?\t ?\n))
                        (goto-char (match-end 0))
                      (setq stop (match-end 0))))
                   ((or (null closer) (member closer unclosed)))
                   ((not (search-forward closer end t))
                    (push closer unclosed)))))
            (_ (when (and (eq (char-after) ?%)
                          (memq (char-before pos) '(nil ?\s ?\t ?\n)))
                 (goto-char (min end (line-end-position))))))
          (when stop
            (push (cons pos stop) spans)
            (goto-char stop))))
      ;; Any line that may hold a comment stays as it is, wherever its `%%'
      ;; stands: text joined to a comment is lost.
      (goto-char beg)
      (while (re-search-forward "\\(?:^\\|[ \t]\\)%%" end t)
        (push (line-beginning-position) comments)
        (push (car comments) breaks)
        (forward-line 1)
        (push (point) breaks)))
    (cons breaks (cons comments spans))))

(defun carve--fill-protecting (spans fill)
  "Call FILL on the accessible text, keeping the blanks in SPANS.
The blanks are control characters while the lines are filled, so they are
neither squeezed nor taken for a place to break."
  (let* ((beg (copy-marker (point-min)))
         (end (copy-marker (point-max) t))
         (free (seq-remove (lambda (char)
                             (save-excursion
                               (goto-char beg)
                               (search-forward (string char) end t)))
                           (number-sequence 1 8)))
         (swaps (and (cdr free) `((?\s . ,(car free)) (?\t . ,(cadr free)))))
         ;; A control character is two columns wide without this.
         (buffer-display-table (copy-sequence (or buffer-display-table
                                                  (make-display-table)))))
    (pcase-dolist (`(,_ . ,char) swaps)
      (aset buffer-display-table char [?\s]))
    (unwind-protect
        (progn
          (save-excursion
            (dolist (span spans)
              (goto-char (car span))
              (while (re-search-forward "[ \t]+" (cdr span) t)
                (let ((from (match-beginning 0)))
                  ;; Blanks around a line break are not content.
                  (unless (or (eolp) (= from (line-beginning-position)))
                    (pcase-dolist (`(,blank . ,char) swaps)
                      (subst-char-in-region from (point) blank char)))))))
          ;; Else every wrapped line has the syntax pass reread the paragraph.
          (let ((parse-sexp-lookup-properties nil))
            (funcall fill)))
      ;; Filling stops with an error at read-only text; the blanks must return.
      (let ((inhibit-read-only t))
        (pcase-dolist (`(,blank . ,char) swaps)
          (subst-char-in-region beg end char blank))))))

(defconst carve--fill-marker-re
  (rx (regexp carve--fence-prefix-re) (opt (in ":^") (one-or-more " ")))
  "The markers in front of the text of a line, a caption marker included.")

(defun carve--fill-behind-marker-p ()
  "Non-nil when only quote and item markers stand before point on its line."
  (let ((pos (point)))
    (save-excursion
      (beginning-of-line)
      (and (looking-at carve--fence-prefix-re) (>= (match-end 0) pos)))))

(defun carve--fill-nobreak (beg)
  "Return a predicate against a break behind the marker of the line at BEG.
Attributes at the start of the text stay with it as well: alone on the line
they would belong to the block.  Neither may a line hold a thematic break or
start like a table row, a fence or a container."
  (let ((text (carve--save-widened
                (goto-char beg)
                (copy-marker
                 (if (looking-at carve--fill-marker-re) (match-end 0) beg)))))
    (lambda ()
      (or (<= (point) text)
          (carve--fill-behind-marker-p)
          (looking-at "[ \t]*\\(?:|\\|```\\|:::\\|%%%\\)")
          (and (eq (char-after text) ?{)
               (string-match-p "\\`\\(?:{[^}\n]*}\\)+[ \t]*\\'"
                               (buffer-substring-no-properties text (point))))
          (let ((line (buffer-substring-no-properties
                       (save-excursion (carve--fill-content t) (point))
                       (point))))
            (or (string-match-p (concat "\\`" carve--thematic-break-re) line)
                (string-match-p "\\`|.*|[ \t]*\\'" line)))))))

(defun carve--fill-keep (spans)
  "Return a predicate against a break inside SPANS, (FROM . TO) pairs."
  (let ((kept (mapcar (lambda (span) (cons (copy-marker (car span))
                                           (copy-marker (cdr span))))
                      spans)))
    (lambda ()
      (let ((pos (save-excursion (skip-chars-backward " \t") (point))))
        (seq-some (lambda (span) (< (car span) pos (cdr span))) kept)))))

(defun carve--fill-break-point (limit)
  "Move to the break point of the script at point, not before LIMIT.
Stay at point where the line must not break at the other place."
  (let ((pos (point))
        (fill-find-break-point-function-table
         (default-toplevel-value 'fill-find-break-point-function-table)))
    (fill-find-break-point limit)
    (when (fill-nobreak-p) (goto-char pos))))

(defconst carve--fill-break-point-table
  (make-char-table 'fill-find-break-point-function-table
                   #'carve--fill-break-point)
  "The table that has filling ask `carve--fill-break-point'.")

(defun carve--fill-lazy-quote-p (beg)
  "Non-nil when the quote marker at BEG is text of the paragraph above."
  (save-excursion
    (goto-char beg)
    (and (looking-at carve--quote-prefix-re)
         ;; Reading the paragraph replays the lines above, so look for text
         ;; directly above the quote lines first.
         (save-excursion (and (re-search-backward "^[ \t]*\\(?:[^> \t\n]\\|$\\)" nil t)
                              (not (looking-at carve--blank-line-re))
                              (not (carve--heading-text-p))))
         (carve--paragraph-state t))))

(defun carve--clip-ranges (ranges beg end)
  "Return the parts of RANGES, (FROM . TO) pairs, between BEG and END."
  (cl-loop for (from . to) in ranges
           for start = (max from beg)
           for stop = (min to end)
           when (< start stop) collect (cons start stop)))

(defun carve--fill-pieces (beg end breaks comments)
  "Return the lines from BEG to END as (FROM . TO), cut at BREAKS, last first.
A part that starts at one of COMMENTS holds a comment and is left out."
  (let (pieces)
    (dolist (pos (sort (cons beg (seq-filter (lambda (pos) (< beg pos end)) breaks))
                       #'>)
                 (nreverse pieces))
      (unless (= pos end)
        (unless (memql pos comments) (push (cons pos end) pieces))
        (setq end pos)))))

(defconst carve--lone-marker-re
  (rx (regexp carve--fence-prefix-re)
      (or (regexp carve--list-marker-re) (** 1 6 ?=) (** 1 6 ?#))
      (zero-or-more (in " \t")) line-end)
  "A line whose text is only a list or heading marker.")

(defun carve--fill-plan (justify all &optional nosqueeze)
  "Return a function that fills the lines around point that may be joined.
JUSTIFY is as in `fill-paragraph'.  With ALL non-nil it fills every such run
of the paragraph.  NOSQUEEZE is as in `fill-region'.  The function returns the
fill prefix of the last run.  It holds until the text above its last line
changes."
  (pcase-let* ((`(,beg . ,end) (carve--save-widened (carve--fill-lines)))
               (`(,breaks ,comments . ,spans) (carve--fill-markup beg end))
               (line (carve--save-widened (line-beginning-position)))
               ;; Text joined to a marker that is alone would open a block.
               (breaks (if (carve--save-widened
                             (goto-char beg)
                             (looking-at carve--lone-marker-re))
                           (cons (1+ (match-end 0)) breaks)
                         breaks))
               (pieces (carve--clip-ranges
                        (seq-filter (lambda (piece)
                                      (or all (and (<= (car piece) line)
                                                   (< line (cdr piece)))))
                                    (carve--fill-pieces beg end breaks comments))
                        (point-min) (point-max)))
               (first (caar (last pieces)))
               (last (cdar pieces)))
    (if (or (not pieces) (carve--save-widened (carve--fill-lazy-quote-p beg)))
        #'ignore
      (setq spans (carve--clip-ranges spans first last))
      (lambda ()
        ;; Read before the blanks in a marker's attributes are masked.
        (let ((fill-nobreak-predicate
               (append
                (list (carve--fill-nobreak beg)
                      ;; Only the blanks are hidden, and a wide character
                      ;; is a place to break as well.
                      (carve--fill-keep
                       (seq-filter (lambda (span)
                                     (save-excursion
                                       (goto-char (car span))
                                       (re-search-forward "[^[:ascii:]]"
                                                          (cdr span) t)))
                                   spans)))
                fill-nobreak-predicate))
              (fill-find-break-point-function-table
               carve--fill-break-point-table)
              ;; These lines hold no comment, only a `%%' in code or text.
              (fill-paragraph-handle-comment nil)
              (fill-paragraph-function nil)
              (runs 0)
              prefix)
          (save-restriction
            (narrow-to-region first last)
            (carve--fill-protecting
             spans
             (lambda ()
               (pcase-dolist (`(,from . ,to) pieces)
                 (save-restriction
                   (narrow-to-region from to)
                   (when all (goto-char from))
                   (let ((used (if nosqueeze
                                   (fill-region-as-paragraph
                                    (point-min) (point-max) justify t)
                                 (fill-paragraph justify))))
                     (when (zerop runs) (setq prefix used)))
                   (setq runs (1+ runs)))))))
          prefix)))))

(defun carve--fillable-line-p (&optional plain)
  "Non-nil unless the line at point stays as it is.
PLAIN non-nil says that no line block or hard-break container stands above."
  (save-excursion
    (beginning-of-line)
    (not (or (carve--save-widened (carve--fill-line-fixed-p))
             (and (not plain) (carve--save-widened (carve--fill-hard-lines-p)))
             (if (looking-at carve--quote-prefix-re)
                 (progn (goto-char (match-end 0))
                        (or (eolp) (looking-at carve--block-line-re)))
               (looking-at carve--paragraph-separate))))))

(defun carve--call-filling (fill)
  "Call FILL, with the quote markers of the line at point as `fill-prefix'."
  (let ((prefix (save-excursion
                  (beginning-of-line)
                  (and (looking-at carve--quote-prefix-re) (match-string 0)))))
    (if (not prefix)
        (funcall fill)
      (let ((fill-prefix prefix)
            (paragraph-separate
             (concat "[ \t\f]*$\\|" (regexp-quote prefix)
                     "\\(?:[ \t]*$\\|" carve--block-line-re
                     "\\|" carve--list-marker-re " \\|\\^ \\)")))
        (funcall fill)))))

(defun carve-fill-paragraph (&optional justify)
  "Fill the Carve paragraph at point; JUSTIFY as `fill-paragraph' does.
A line in a code or comment block, a line block or a hard-break container, a
line with a comment, or a single-line block (heading, table row, fence,
container fence, attribute line, thematic break, definition term), is left
alone.  A hard break stays at the end of its line, and the blanks in inline
code, a link destination or an attribute block are kept.  A quoted paragraph
is filled behind its markers."
  (save-excursion
    (beginning-of-line)
    (when (carve--fillable-line-p)
      (carve--call-filling (carve--fill-plan justify nil)))
    t))

(defun carve--fill-region-lines (from to justify nosqueeze to-eop)
  "Fill the Carve paragraphs on the lines between FROM and TO.
JUSTIFY, NOSQUEEZE, TO-EOP and the value are as in `fill-region', and each
paragraph is filled as `carve-fill-paragraph' does it."
  (save-excursion
    (save-restriction
      (goto-char (max from to))
      (when to-eop
        (skip-chars-backward "\n")
        (goto-char (min (point-max)
                        (cdr (carve--save-widened (carve--fill-lines))))))
      (unless (bolp) (forward-line 1))
      (narrow-to-region (save-excursion (goto-char (min from to))
                                        (line-beginning-position))
                        (point))
      (goto-char (point-max))
      ;; Read all paragraphs before the first change, which would make the
      ;; mode read the blocks again, and fill them from the last one up.
      (let ((more (< (point-min) (point-max)))
            (opener (carve--save-widened
                      (goto-char (point-min))
                      (re-search-forward carve--hard-lines-opener-re nil t)))
            (carve--fill-last-markup t)
            (first t)
            plans prefix)
        (when (and more (bolp)) (forward-line -1))
        (while more
          (beginning-of-line)
          (when (carve--fillable-line-p (not (and opener (< opener (point)))))
            ;; The first line has the markers that every line shares.
            (goto-char (max (point-min)
                            (car (carve--save-widened (carve--fill-lines)))))
            (push (cons (point) (carve--fill-plan justify t nosqueeze)) plans))
          (setq more (and (not (bobp)) (zerop (forward-line -1)))))
        (pcase-dolist (`(,pos . ,plan) (nreverse plans))
          (goto-char pos)
          (let ((used (carve--call-filling plan)))
            ;; The last paragraph is filled first.
            (when first (setq prefix used first nil))))
        prefix))))

(defun carve--fill-region (fill-region from to &optional justify nosqueeze to-eop)
  "Advice for FILL-REGION: fill FROM to TO by the rules of `carve-mode'.
JUSTIFY, NOSQUEEZE and TO-EOP are the other arguments of `fill-region'."
  (if (eq fill-paragraph-function #'carve-fill-paragraph)
      (unless (and (= from to) (not to-eop))
        (carve--fill-region-lines from to justify nosqueeze to-eop))
    (funcall fill-region from to justify nosqueeze to-eop)))

(defun carve--auto-fill ()
  "Break the line at point as `do-auto-fill' does, by the rules of filling."
  (let ((column (current-fill-column)))
    (cond
     ((or (null column) (<= (current-column) column)) (do-auto-fill))
     ((carve--fillable-line-p)
      (carve--call-filling
       (lambda ()
         (pcase-let* ((`(,beg . ,end) (carve--save-widened (carve--fill-lines)))
                      (`(,_ ,comments . ,spans) (carve--fill-markup beg end))
                      (fill-nobreak-predicate
                       (append
                        (list (carve--fill-nobreak beg)
                              (carve--fill-keep
                               (carve--clip-ranges spans (line-beginning-position)
                                                   (line-end-position))))
                        fill-nobreak-predicate))
                      (fill-find-break-point-function-table
                       carve--fill-break-point-table))
           (unless (or (carve--save-widened (carve--fill-lazy-quote-p beg))
                        (memql (carve--save-widened (line-beginning-position))
                              comments)
                       (carve--fill-unfinished-p))
             (do-auto-fill)))))))))

(defun carve--fill-unfinished-p ()
  "Non-nil when point is in a table row, link tail or attributes still typed."
  (or (save-excursion (carve--fill-content t) (eq (char-after) ?|))
      (looking-back "\\(?:\\](\\|{[.#]\\)[^)}\n]*" (line-beginning-position))))

;;;; Helper matchers

(defconst carve--heading-re
  ;; MARKER REQUIRES CONTENT, and a RUN of spaces is not content: carve-rs
  ;; renders `#<space><space>' as `<p>#</p>'.  `one-or-more not-newline'
  ;; happily matched those spaces, so the separator was doing the content's
  ;; job.  `(in " \t")' for the separator and `(not (in " \t\n"))' for the
  ;; first content character - the newline in that set is what makes it bite.
  (rx line-start (zero-or-more (in " \t"))
      (group (or (** 1 6 ?=) (** 1 6 ?#))) (group (one-or-more " "))
      (group (not (in " \t\n")) (zero-or-more not-newline)) line-end)
  "Match a heading line: `=' or `#' markers (C2-B-151, C2-B-152).")

(cl-defstruct carve--host-line
  "Continuation states and opaque boundaries at a physical line."
  states opener implicit)

(defvar-local carve--host-lines nil
  "Host records indexed by physical line start.")

(defvar-local carve--last-host-pos 0
  "Upper bound on cached host positions.")

(defun carve--host-line-at (pos)
  "Return the host record at POS, creating it if needed."
  (unless carve--host-lines (setq carve--host-lines (make-hash-table :test 'eql)))
  (setq carve--last-host-pos (max pos carve--last-host-pos))
  (or (gethash pos carve--host-lines)
      (puthash pos (make-carve--host-line) carve--host-lines)))

(defun carve--opaque-start (pos)
  "Return the opener for an opaque block ending at POS."
  (let ((line (and carve--host-lines (gethash pos carve--host-lines))))
    (and line (carve--host-line-opener line))))

(defun carve--implicit-end-p (pos)
  "Return non-nil if an opaque block ended implicitly at POS."
  (let ((line (and carve--host-lines (gethash pos carve--host-lines))))
    (and line (carve--host-line-implicit line))))

(defun carve--cached-replay (pos host)
  "Return cached replay state at POS for HOST."
  (let ((line (and carve--host-lines (gethash pos carve--host-lines))))
    (and line (cdr (assoc host (carve--host-line-states line))))))

(defun carve--cache-replay (pos host state)
  "Record the replay STATE at POS for HOST."
  (push (cons host state) (carve--host-line-states (carve--host-line-at pos))))

(defun carve--invalidate-hosts (beg _end)
  "Invalidate the suffix from BEG while old line positions are still valid."
  (when (and carve--host-lines (> (hash-table-count carve--host-lines) 0))
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (carve--attachment-change-start beg))
        (let ((more t) (last carve--last-host-pos))
          (setq carve--last-host-pos (min last (max 0 (1- (point)))))
          (while (and more (<= (point) last))
            (remhash (point) carve--host-lines)
            (setq more (and (not (eobp)) (zerop (forward-line 1))))))))))

(cl-defstruct (carve--body (:constructor carve--body (column kind)))
  "A persistent continuation column and the kind of block that owns it."
  column kind)

(cl-defstruct (carve--replay (:constructor carve--replay
                                      (width paragraph bodies divs &optional label depth)))
  "Line block width, paragraph context, indentation bodies and open divs.
A div is ((SIZE . HARD) . BODY), HARD non-nil for a hard-break container."
  width paragraph bodies divs label depth)

(defconst carve--empty-replay (carve--replay nil nil nil nil))

(defun carve--with-paragraph (state paragraph)
  "Replace the paragraph of STATE with PARAGRAPH without closing containers."
  (carve--replay (carve--replay-width state) paragraph
                 (carve--replay-bodies state) (carve--replay-divs state)))

(defun carve--body-column-at (state)
  "Return the innermost continuation column in STATE."
  (when (car (carve--replay-bodies state)) (carve--body-column (car (carve--replay-bodies state)))))

(defun carve--source-column ()
  "Count source characters through point, expanding tabs at four-column stops."
  (save-excursion
    (let ((end (point)) (col 0) start)
      (beginning-of-line)
      (setq start (point))
      (save-match-data
        (while (search-forward "\t" end t)
          (setq col (+ col (- (point) start 1))
                col (+ col (- 4 (% col 4)))
                start (point))))
      (+ col (- end start)))))

(defun carve--lazy-body-marker-p (state pad)
  "Check whether a marker at PAD continues the paragraph in STATE."
  (or (eq (carve--replay-paragraph state) 'prose)
      (and (eq (carve--replay-paragraph state) 'quote) (not (carve--body-column-at state)))
      (and (or (eq (carve--replay-paragraph state) 'quote) (memq (carve--replay-paragraph state) '(item attachment))) (looking-at "\\[\\^"))
      (and (eq (carve--replay-paragraph state) 'div-prose) (>= pad (or (carve--body-column-at state) 0)))
      (and (memq (carve--replay-paragraph state) '(definition footnote))
           (not (seq-some (lambda (body)
                            (and (eq (carve--body-kind body) 'item)
                                 (< pad (carve--body-column body))))
                          (carve--replay-bodies state)))
           (< pad (or (carve--body-column-at state) 1))
           (not (looking-at (if (eq (carve--replay-paragraph state) 'footnote) "\\[\\^" ": "))))))

(defun carve--replay-markers (base columns state)
  "Read body markers relative to BASE, extending COLUMNS under STATE."
  (when (and (not (carve--lazy-body-marker-p state (- (carve--source-column) base)))
             (carve--ordered-interruption-p state (- (carve--source-column) base)))
    (while (and (looking-at carve--fence-item-re)
                (carve--valid-body-prefix-p t)
                (or (string-match-p "\\] \\'" (match-string 0))
                    (save-excursion (goto-char (match-end 0))
                                    (skip-chars-forward " \t") (not (eolp)))))
      (push (carve--body (1+ (- (carve--source-column) base))
                         (pcase (char-after) (?: 'description) (?\[ 'footnote) (_ 'item)))
            columns)
      (goto-char (match-end 0))
      (skip-chars-forward " \t")))
  columns)

(defun carve--line-block-width (state pad)
  "Return the line block width in STATE if PAD still belongs to it."
  (and (>= pad (or (carve--body-column-at state) 0)) (carve--replay-width state)))

(defun carve--caption-position-p (&optional comments)
  "Return non-nil on the line directly below a caption host.
With COMMENTS non-nil, comment lines may stand between the two."
  (save-excursion
    (beginning-of-line)
    (let (moved)
      (while (and (setq moved (zerop (forward-line -1)))
                  comments
                  (eq (carve--line-kind) 'comment)))
      (and moved (looking-at carve--caption-host-re)))))

(defun carve--paragraph-quote-depth ()
  "Return quote depth for paragraph content, or nil for another block."
  (save-excursion
    (let ((depth 0))
      (while (looking-at "> ")
        (setq depth (1+ depth))
        (forward-char 2)
        (skip-chars-forward " \t")
        (while (and (looking-at carve--fence-item-re) (carve--valid-body-prefix-p t))
          (goto-char (match-end 0))
          (skip-chars-forward " \t")))
      (and (not (eolp))
           (or (eq (carve--line-kind) 'text)
               (and (eq (carve--line-kind) 'marker)
                    (looking-at (rx (+ alnum) (in ".)")))
                    (not (and (looking-at carve--fence-item-re)
                              (carve--valid-body-prefix-p t))))
               (and (eq (carve--line-kind) 'caption) (not (carve--caption-position-p))))
           depth))))

(defun carve--replay-content (state base pad)
  "Read content at PAD from BASE with the prior container STATE."
  (let* ((kind (carve--line-kind))
         (lazy (and (carve--replay-paragraph state) (not (eq (carve--replay-paragraph state) 'div)) (not (eq (carve--replay-paragraph state) 'label))
                    (not (and (eq (carve--replay-paragraph state) 'definition) (looking-at ":: ")))
                    (not (and (eq (carve--replay-paragraph state) 'quote) (>= pad (or (carve--body-column-at state) 0))
                              (save-excursion
                                (when (looking-at carve--quote-prefix-re)
                                  (dotimes (_ (carve--replay-depth state))
                                    (when (looking-at "[ \t]*>\\(?: \\|$\\)")
                                      (goto-char (match-end 0))))
                                  (skip-chars-forward " \t")
                                  (or (eolp) (eq (carve--line-kind) 'block))))))
                    (or (memq kind '(text opener))
                        ;; Directly below a quote it describes the quote.
                        (and (eq kind 'caption)
                             (not (and (eq (carve--replay-paragraph state) 'quote)
                                       (carve--caption-position-p))))
                        (and (eq kind 'marker)
                             (or (carve--lazy-body-marker-p state pad)
                                 (not (carve--ordered-interruption-p state pad)))))))
         (columns (if lazy (carve--replay-bodies state)
                    (seq-drop-while (lambda (body) (> (carve--body-column body) pad)) (carve--replay-bodies state))))
         (active (carve--replay-markers base columns state))
         (definition (and active
                          (pcase (carve--body-kind (car active))
                            ('description 'definition) ('footnote 'footnote))))
         (width (and (looking-at (rx (group (>= 3 ?:)) (+ " ") "|"))
                     (length (match-string 1))))
         (depth (carve--paragraph-quote-depth))
         (paragraph (if (and (not lazy)
                             (or (not (eq (char-after) ?^)) (carve--caption-position-p))
                             (looking-at (rx (or (** 1 6 ?#) (** 1 6 ?=) "::" "^"
                                                 (seq "*[" (+ alnum) "]:"))
                                             (+ " ") (not (in " \t\n")))))
                        'label
                      (and (not width)
                         (or lazy depth)
                         (cond ((and lazy (eq (carve--replay-paragraph state) 'quote)) (carve--replay-paragraph state))
                               ((and (not lazy) depth (> depth 0)) 'quote)
                               ((and (eq active columns)
                                     (carve--replay-divs state)
                                     (eq (cdar (carve--replay-divs state)) (car active)))
                                'div-prose)
                               ((null active) 'prose)
                               ((and (eq (carve--replay-paragraph state) 'footnote) (cdr active)) 'footnote)
                               (definition)
                               ((and lazy (memq (carve--replay-paragraph state) '(definition footnote)))
                                (carve--replay-paragraph state))
                               (t 'item))))))
    (when (and active (not (eq active columns))
               (looking-at (rx "+" (* (in " \t")) line-end))
               (save-excursion (forward-line 1)
                               (looking-at (rx (or "```" "%%%")))))
      (setq paragraph 'attachment))
    (let ((divs (seq-drop-while (lambda (entry) (and (cdr entry) (not (memq (cdr entry) active))))
                                (carve--replay-divs state))))
      (when (and (not width) (looking-at carve--div-start-re)
                 (looking-at (rx (group (>= 3 ?:)) (* " "))))
        (let* ((size (length (match-string 1)))
               (bare (= (match-end 0) (line-end-position)))
               (rest (and bare (seq-drop-while (lambda (entry) (> (caar entry) size)) divs))))
          (if rest (setq divs (cdr rest))
            (push (cons (cons size (looking-at ":+ +\\\\")) (car active)) divs)
            (setq paragraph 'div))))
      (carve--replay width paragraph active divs
                     (and (eq paragraph 'label) (- (carve--source-column) base))
                     (and (eq paragraph 'quote)
                          (if lazy (carve--replay-depth state) depth))))))

(defun carve--enter-replay-host (host)
  "Enter HOST on a continuation or on the line opening its items."
  (catch 'outside
    (dolist (part host)
      (skip-chars-forward " \t")
      (cond
       ((eq part 'quote)
        (unless (looking-at ">\\(?: \\|$\\)") (throw 'outside nil))
        (goto-char (match-end 0)))
       ((and (looking-at carve--fence-item-re) (carve--valid-body-prefix-p))
        (goto-char (match-end 0)))
       ((< (carve--source-column) (carve--body-column part)) (throw 'outside nil))))
    t))

(defun carve--region-marker-p ()
  "Recognize a structural region marker under C2-B-217."
  (let ((case-fold-search nil))
    (looking-at
     (rx (* (in " \t")) "%%" (* (in " \t")) "#"
         (or (seq "region" (+ (in " \t")) (in "a-zA-Z_") (* (in "a-zA-Z0-9_-")))
             (seq "endregion" (opt (+ (in " \t")) (in "a-zA-Z_") (* (in "a-zA-Z0-9_-")))))
         (* (in " \t")) line-end))))

(defun carve--next-host-state (host state)
  "Read a line under HOST given STATE (line block, paragraph, columns)."
  (if (not (carve--enter-replay-host host))
      (and (carve--replay-paragraph state) (not (looking-at "[ \t]*$"))
           (memq (carve--line-kind) '(text indented opener caption comment marker))
           state)
    (when (and host (save-excursion
                      (beginning-of-line)
                      (skip-chars-forward " \t")
                      (looking-at carve--fence-item-re)))
      (setq state carve--empty-replay))
    (let* ((base (carve--source-column))
           (pad (progn (skip-chars-forward " \t") (- (carve--source-column) base))))
      (cond
       ((eolp) (carve--with-paragraph state nil))
       ((and (eq (carve--replay-paragraph state) 'label) (> pad (carve--replay-label state))
             (not (eq (carve--line-kind) 'block))
             (not (carve--region-marker-p))
             (not (and (carve--replay-bodies state)
                       (looking-at carve--fence-item-re)
                       (carve--valid-body-prefix-p t)
                       (carve--ordered-interruption-p state pad)))) state)
       ((and (or (carve--replay-bodies state) (eq (carve--replay-paragraph state) 'quote)) (bolp) (carve--fence-attachment-p))
        (carve--with-paragraph state 'attachment))
       ((and (eq (carve--replay-paragraph state) 'attachment) (looking-at (rx (or "```" "%%%"))))
        (carve--replay nil nil (carve--replay-bodies state) (carve--replay-divs state)))
       ((or (carve--line-block-width state pad)
            (and (carve--replay-width state) (eq (carve--replay-paragraph state) 'stanza) (eq (carve--line-kind) 'text)))
        (if (and (looking-at (rx (group (+ ":")) (* (in " \t")) line-end))
                 (>= (length (match-string 1)) (carve--replay-width state)))
            (carve--replay nil nil (carve--replay-bodies state) (carve--replay-divs state))
          (carve--with-paragraph state 'stanza)))
       ((carve--region-marker-p)
        (carve--replay nil nil (seq-drop-while (lambda (body) (> (carve--body-column body) pad)) (carve--replay-bodies state)) (carve--replay-divs state)))
       ((looking-at "%%\\(?:[^%]\\|$\\)")
        (if (not (save-excursion
                   (and (zerop (forward-line -1))
                        (carve--implicit-end-p (point)))))
            state
          (carve--replay nil nil (if (> (or (carve--body-column-at state) 0) pad)
                                  (cdr (carve--replay-bodies state)) (carve--replay-bodies state)) (carve--replay-divs state))))
       (t (carve--replay-content state base pad))))))

(defun carve--prior-host-state (host)
  "Return the state before this line under HOST, reusing earlier lines."
  (carve--save-widened
    (beginning-of-line)
    (carve--verbatim-scan (point))
    (let ((quoted (memq 'quote host)) lines state nearest)
      (while (and (not (setq state (carve--cached-replay (point) host)))
                  (zerop (forward-line -1))
                  (or (not quoted)
                      (and (not (looking-at "[ \t]*$"))
                           (or (and nearest (<= nearest (point)))
                               (setq nearest
                                     (save-excursion
                                       (end-of-line)
                                       (and (re-search-backward ">\\|^[ \t]*$" nil t)
                                            (eq (char-after) ?>)
                                            (line-beginning-position))))))))
        (let ((last (point)))
          (goto-char (or (carve--opaque-start last) last))
          (push (cons (point) last) lines)))
      (unless state (setq state carve--empty-replay))
      (dolist (line lines)
        (goto-char (car line))
        (unless (and (carve--replay-width state) (< (car line) (cdr line))
                     (save-excursion
                       (and (carve--enter-host host)
                            (let ((base (current-column)))
                              (skip-chars-forward " \t")
                              (carve--line-block-width state (- (current-column) base))))))
          (setq state (or (carve--next-host-state host state) carve--empty-replay)))
        (when (and (< (car line) (cdr line)) (not (eq (carve--replay-paragraph state) 'stanza)))
          (setq state (carve--with-paragraph state nil)))
        (goto-char (cdr line))
        (forward-line 1)
        (carve--cache-replay (point) host state))
      state)))

(defun carve--matching-body (pad bodies)
  "Find the innermost of BODIES continued by PAD columns."
  (seq-find (lambda (body) (<= (carve--body-column body) pad)) bodies))

(defun carve--fence-host (opener)
  "Return quote markers and minimum continuation columns before OPENER."
  (save-excursion
    (goto-char opener)
    (beginning-of-line)
    (let (host explicit (base 0) (tab-width 4))
      (while (< (point) opener)
        (skip-chars-forward " \t" opener)
        (let* ((pad (- (carve--source-column) base))
               (item (and (not explicit) (> pad 0)
                          (carve--matching-body pad
                                    (carve--replay-bodies (carve--prior-host-state (reverse host)))))))
          (when item (push item host))
          (cond
           ((looking-at "> ")
            (forward-char 2)
            (setq base (carve--source-column))
            (push 'quote host))
           ((looking-at carve--fence-item-re)
            (let* ((outer (and (carve--body-p (car host)) (pop host)))
                   (width (+ (1+ pad) (if (and outer (not item))
                                          (carve--body-column outer) 0)))
                   (kind (pcase (char-after) (?: 'description) (?\[ 'footnote) (_ 'item))))
              (push (carve--body width kind) host))
            (setq explicit t base (1+ (carve--source-column)))
            (goto-char (match-end 0)))
           (t (goto-char opener)))))
      (nreverse host))))

(defun carve--fence-quote-depth (opener)
  "Count quotes around OPENER, including those following item markers."
  (save-match-data
    (seq-count (lambda (part) (eq part 'quote)) (carve--fence-host opener))))

(defun carve--enter-host (host &optional closer)
  "Advance past HOST on this line and return non-nil if it owns the line.
A comment CLOSER can occur after only some of the markers."
  (catch 'outside
    (dolist (part host)
      (when (and closer (looking-at closer)) (throw 'outside t))
      (if (eq part 'quote)
          (progn
            (skip-chars-forward " \t")
            (unless (looking-at ">\\(?: \\|$\\)") (throw 'outside nil))
            (goto-char (match-end 0)))
        (let ((target (+ (current-column) (carve--body-column part))))
          (while (and (< (current-column) target) (memq (char-after) '(32 9)))
            (forward-char))
          (unless (or (eolp) (>= (current-column) target))
            (throw 'outside nil)))))
    t))

(defun carve--record-opaque (beg end)
  "Skip the payload between BEG and END when replaying host markers."
  (save-excursion
    (goto-char beg)
    (let ((start (line-beginning-position)))
      (goto-char end)
      (when (> (line-beginning-position) start)
        (setf (carve--host-line-opener (carve--host-line-at (line-beginning-position))) start)))))

(defun carve--fence-end (opener run)
  "Find the end of RUN at OPENER and remember which lines are opaque."
  (let* ((tab-width 4)
         (end (carve--scan-fence-end opener run)))
    (carve--record-opaque opener (cdr end))
    (when (= (car end) (cdr end))
      (save-excursion
        (goto-char (cdr end))
        (setf (carve--host-line-implicit (carve--host-line-at (line-beginning-position))) t)))
    end))

(defun carve--fence-attachment-p ()
  "Check the standalone plus and target before dropping a fence host."
  (and (looking-at (rx "+" (* (in " \t")) line-end))
       (save-excursion
         (forward-line -1)
         (not (looking-at (rx (* (in " \t>")) line-end))))
       (save-excursion
         (forward-line 1)
         (while (and (looking-at "[ \t]*%%\\(?:[^%]\\|$\\)")
                     (not (save-excursion (skip-chars-forward " \t")
                                          (carve--region-marker-p))))
           (forward-line 1))
         (and (not (eobp)) (not (looking-at "[ \t]\\|$"))
              (not (carve--region-marker-p))))))

(defun carve--attachment-host-p (opener host)
  "Check whether HOST at OPENER ends in an item or quote."
  (save-excursion
    (goto-char opener)
    (let* ((inner (car (last host)))
           (quote (eq inner 'quote))
           (state (carve--prior-host-state (if quote host (butlast host))))
           (div (car (carve--replay-divs state))))
      (and (or quote (eq (carve--body-kind inner) 'item))
           (not (and div (eq (cdr div) (unless quote inner))))))))

(defun carve--scan-fence-end (opener run)
  "Find the bounds of the closer for RUN at OPENER (C2-B-109 to C2-B-111).
A container end acts as an empty closer on the last owned line."
  (save-match-data
    (save-excursion
      (goto-char opener)
      (forward-line 1)
      (let* ((host (carve--fence-host opener))
             (comment (eq (aref run 0) ?%))
             (width (and comment (carve--owning-line-block opener)))
             (stanza (and width (save-excursion (goto-char opener)
                                                (eq (carve--replay-paragraph (carve--prior-host-state
                                                           (if (eq (car (last host)) 'quote)
                                                               host (butlast host))))
                                                    'stanza))))
             (pending-blank nil)
             (boundary (and width (concat "[ \t]*" (make-string width ?:) ":*[ \t]*$")))
             (bare (concat "[ \t]*" run (substring run 0 1) "*[ \t]*$")))
        (catch 'end
          (while (not (eobp))
            (let ((start (point)))
              (when (and host (not width) (carve--fence-attachment-p)
                         (carve--attachment-host-p opener host))
                (setq host nil))
              (when (or (not (or (carve--enter-host host (and comment bare))
                                 (and stanza (not pending-blank) (or (eq (carve--line-kind) 'text)
                                                 (and (eq (carve--line-kind) 'comment)
                                                      (not (carve--region-marker-p)))))))
                        (and boundary (looking-at boundary)))
                (throw 'end (cons (1- start) (1- start))))
              (when stanza (setq pending-blank (looking-at "[ \t]*$")))
              (when (looking-at bare)
                (throw 'end (cons (point) (line-end-position)))))
            (forward-line 1))
          (cons (point-max) (point-max)))))))

(defun carve--search-outside-metadata (re limit)
  "Search for RE before LIMIT, skipping metadata blocks font-lock has painted."
  (let (found)
    (while (and (setq found (re-search-forward re limit t))
                (eq (get-text-property (match-beginning 0) 'face)
                    'carve-frontmatter-face)))
    found))

(defun carve--paint-quote-markers (beg end depth)
  "Paint the first DEPTH quote markers of the lines from BEG to END.
A marker past DEPTH is code of the fence body."
  (when (> depth 0)
    (save-excursion
      (goto-char beg)
      (while (< (point) end)
        (put-text-property (point)
                           (save-excursion
                             (move-to-column (carve--quote-content-column depth))
                             (min (point) end))
                           'face 'carve-blockquote-face)
        (forward-line 1)))))

(defconst carve--fence-or-comment-re
  (concat "\\(?:" carve--verbatim-fence-re "\\)\\|\\(?:"
          carve--comment-fence-re "\\)")
  "A code fence line (group 1) or a comment fence line (group 2).")

(defun carve--search-fence-opener (limit)
  "Search for a line before LIMIT that opens a code, raw, or math fence.
Match data as for `carve--verbatim-fence-re'.  A `%%%' comment block is
stepped over whole: a fence in it is comment."
  (let (found)
    (while (and (not found)
                (carve--search-outside-metadata carve--fence-or-comment-re limit))
      (cond
       ((match-beginning 1) (setq found (carve--fence-line-opens-p)))
       ((save-match-data (carve--active-prefix-p))
        (let ((end (carve--fence-end (match-beginning 2) (match-string 2))))
          (goto-char (min limit (cdr end)))))))
    found))

(defun carve--fontify-fenced-blocks (limit)
  "Search for a fenced code, raw, or math block between point and LIMIT.
Set match groups so font-lock can color the opener, body, and closer.
Group 1 is the whole opener line, group 2 the body, group 3 the closer,
group 4 the `=FORMAT' token of a raw block and group 5 the attribute run
ending the opener (each empty when there is none)."
  (catch 'done
    (while (carve--search-fence-opener limit)
      (let* ((fence (match-string 1))
             (len (length fence))
             (opener-beg (match-beginning 1))
             (opener-end (save-excursion
                           (goto-char opener-beg)
                           (line-end-position)))
             (format-beg (save-excursion
                           (goto-char (+ opener-beg len))
                           (when (looking-at (rx (zero-or-more (in " \t"))
                                                 "=" (one-or-more (in "a-zA-Z0-9_-"))))
                             (skip-chars-forward " \t")
                             (point))))
             (format-end (and format-beg (match-end 0)))
             (closer (carve--fence-end opener-beg fence))
             ;; A raw fence takes no attributes (C2-B-105).
             (run (and (not format-beg)
                       (save-excursion
                         (goto-char opener-beg)
                         (beginning-of-line)
                         (and (looking-at carve--code-opener-attribute-re)
                              (cons (match-beginning 1) (match-end 1)))))))
        (let ((closer-beg (car closer))
              (closer-end (cdr closer)))
          ;; Match data: 0=all 1=opener line 2=body 3=closer 4=raw format
          ;; 5=attribute run.
          (set-match-data
           (list opener-beg closer-end
                 opener-beg opener-end                 ; opener line
                 (min (1+ opener-end) closer-beg) closer-beg ; body
                 closer-beg closer-end                 ; closer
                 (or format-beg opener-beg)            ; raw `=FORMAT'
                 (or format-end opener-beg)
                 (or (car run) opener-beg)             ; attribute run
                 (or (cdr run) opener-beg)))
          (put-text-property (match-beginning 2) closer-end 'carve-fence-body t)
          ;; Inside a quote the markers of the body lines stay quote
          ;; markers; the body's code face keeps them.
          (carve--paint-quote-markers (min (1+ opener-end) closer-beg)
                                      closer-beg
                                      (carve--fence-quote-depth opener-beg))
          (goto-char closer-end)
          (throw 'done t))))
    nil))

;;;; Native fontification of fence bodies

(define-derived-mode carve-csv-mode fundamental-mode "Carve CSV")
(define-derived-mode carve-tsv-mode fundamental-mode "Carve TSV")

(defun carve--fontify-delimited-body (beg end separator)
  "Fontify delimited fields from BEG to END using SEPARATOR."
  (let ((pos beg)
        (field-start t)
        (header t)
        ;; Emacs 29's operator face is unstyled by default, so the keyword
        ;; face underneath keeps the separator visible; a theme that styles
        ;; the operator face still wins.
        (delimiter-face (if (facep 'font-lock-operator-face)
                            '(font-lock-operator-face font-lock-keyword-face)
                          'font-lock-keyword-face)))
    (while (< pos end)
      (let ((char (char-after pos)))
        (cond
         ((eq char separator)
          (font-lock-prepend-text-property pos (1+ pos) 'face delimiter-face)
          (setq field-start t))
         ((eq char ?\n)
          (setq field-start t header nil))
         ((and field-start (eq char ?\"))
          (let ((start pos)
                (escapes nil)
                (closed nil))
            (setq pos (1+ pos))
            (while (and (< pos end) (not closed))
              (when (eq (char-after pos) ?\")
                (if (and (< (1+ pos) end) (eq (char-after (1+ pos)) ?\"))
                    (progn (push pos escapes) (setq pos (1+ pos)))
                  (setq closed t)))
              (setq pos (1+ pos)))
            (font-lock-prepend-text-property start pos 'face 'font-lock-string-face)
            (when header
              (font-lock-prepend-text-property start pos 'face 'bold))
            (dolist (escape escapes)
              (font-lock-prepend-text-property
               escape (+ escape 2) 'face
               (if (facep 'font-lock-escape-face)
                   'font-lock-escape-face 'font-lock-string-face)))
            (setq pos (1- pos) field-start nil)))
         (t
          (font-lock-prepend-text-property
           pos (1+ pos) 'face 'font-lock-variable-name-face)
          (when header
            (font-lock-prepend-text-property pos (1+ pos) 'face 'bold))
          (setq field-start nil))))
      (setq pos (1+ pos)))))

(defvar carve--native-fontifying nil
  "Non-nil while a fence body is being fontified in a temporary buffer.
A carve fence inside that body keeps the plain code face, so a carve body
never recurses into the temporary buffer it is already being fontified in.")

(defvar carve--native-buffers nil
  "Alist of MODE to its reusable temporary fontification buffer.
The value is the symbol `failed' when MODE could not be set up.")

(defun carve--fence-lang-mode (lang)
  "Return the major mode that fontifies a fence of language LANG, or nil."
  (let* ((key (downcase lang))
         (entry (assoc key carve-code-lang-modes))
         (candidates
          (cond
           (entry (let ((v (cdr entry))) (if (listp v) v (list v))))
           ((string-match-p "\\`[a-z0-9+_-]+\\'" key)
            (list (intern (concat key "-mode"))))))
         (mode (seq-find #'fboundp candidates)))
    (when mode
      (let ((remap (and (boundp 'major-mode-remap-alist)
                        (cdr (assq mode major-mode-remap-alist)))))
        (if (and remap (fboundp remap)) remap mode)))))

(defun carve--native-buffer (mode)
  "Return the temporary buffer that fontifies MODE, or nil when MODE fails."
  (let ((buf (cdr (assq mode carve--native-buffers))))
    (cond
     ((eq buf 'failed) nil)
     ((buffer-live-p buf) buf)
     (t
      (setq buf (generate-new-buffer (format " *carve-fontify:%s*" mode)))
      (condition-case nil
          (with-current-buffer buf
            ;; No user hooks: an LSP client or linter has no business in a
            ;; scratch buffer that exists only to borrow faces.
            (delay-mode-hooks (funcall mode))
            (setf (alist-get mode carve--native-buffers) buf))
        (error
         (kill-buffer buf)
         (setf (alist-get mode carve--native-buffers) 'failed)
         nil))))))

(defun carve--fence-lang ()
  "Return the language word of the fence opener in match group 1, or nil."
  (let ((opener (match-string-no-properties 1)))
    (when (string-match (rx string-start (zero-or-more (in " \t"))
                            (>= 3 ?`)
                            (zero-or-more (in " \t")) (opt "=")
                            (group (not (in " \t{=`~"))
                                   (zero-or-more (not (in " \t{")))))
                        opener)
      (match-string 1 opener))))

(defun carve--fontify-fence-natively ()
  "Paint the fence body in match group 2 with its language's faces.
The body already carries `carve-code-face'; each native face is prepended
to it, so text the language leaves plain keeps the code face.  Always
returns nil, so font-lock itself applies nothing."
  (when (and carve-fontify-code-blocks-natively
             (match-beginning 2)
             (< (match-beginning 2) (match-end 2))
             ;; A quoted body holds the quote markers, which are no code.
             (zerop (carve--fence-quote-depth (match-beginning 1))))
    (save-match-data
      (let* ((beg (match-beginning 2))
             (end (match-end 2))
             (lang (carve--fence-lang))
             (mode (and lang (carve--fence-lang-mode lang)))
             (buf (and mode
                       (not (memq mode '(carve-csv-mode carve-tsv-mode)))
                       (not (and carve--native-fontifying
                                 (provided-mode-derived-p mode 'carve-mode)))
                       (carve--native-buffer mode))))
        (when (memq mode '(carve-csv-mode carve-tsv-mode))
          (carve--fontify-delimited-body
           beg end (if (eq mode 'carve-csv-mode) ?, ?\t)))
        (when buf
          (let ((text (buffer-substring-no-properties beg end)))
            (condition-case nil
                (with-current-buffer buf
                  ;; An unchanged body is not refontified: jit-lock hands a
                  ;; long block to this matcher once per chunk.
                  (unless (string= text (buffer-substring-no-properties
                                         (point-min) (point-max)))
                    (let ((inhibit-read-only t)
                          (carve--native-fontifying t))
                      (erase-buffer)
                      (insert text)
                      (font-lock-ensure))))
              (error (setq buf nil)))
            (when buf
              (let ((pos 1)
                    (stop (1+ (length text))))
                (while (< pos stop)
                  (let ((next (next-single-property-change pos 'face buf stop))
                        (face (get-text-property pos 'face buf)))
                    (when face
                      (font-lock-prepend-text-property
                       (+ beg pos -1) (+ beg next -1) 'face face))
                    (setq pos next))))))))))
  nil)

(defun carve--fontify-comment-blocks (limit)
  "Search for a comment block before LIMIT, preserving quote markers."
  (catch 'found
    (while (carve--search-outside-metadata carve--comment-fence-re limit)
      (let* ((beg (match-beginning 1))
             (face (get-text-property beg 'face)))
        (unless (or (memq 'carve-code-face (if (listp face) face (list face)))
                    (not (save-match-data (carve--active-prefix-p))))
          (let ((end (min limit (cdr (carve--fence-end beg (match-string 1))))))
            ;; Replace the syntax table's line-comment delimiter faces too.
            (put-text-property beg end 'face 'font-lock-comment-face)
            (put-text-property beg end 'carve-fence-body t)
            (carve--paint-quote-markers (min end (1+ (line-end-position)))
                                        end (carve--fence-quote-depth beg))
            (goto-char end)
            (set-match-data (list beg end))
            (throw 'found t)))))
    nil))

(defconst carve--hyphen-run-re
  (rx (group (>= 2 "-")) (not (in "-")))
  "Match a run of two or more hyphens, bounded on the right.")

(defconst carve--arrows
  '("-->" "<--" "<-->" "--->" "<---" "<--->"
    "==>" "<==" "<==>" "===>" "<===" "<===>")
  "Complete arrow runs from C2-I-115.")

(defun carve--adjacent-arrow-prefix (run)
  "Return the first arrow in RUN when another arrow follows it."
  (catch 'found
    (dolist (arrow carve--arrows)
      (when (and (string-prefix-p arrow run)
                 (member (substring run (length arrow)) carve--arrows))
        (throw 'found arrow)))
    nil))

(defun carve--fontify-operator-run (limit)
  "Find a complete arrow or exact comparison sign before LIMIT."
  (catch 'found
    (while (re-search-forward "[<>=!-]\\{2,\\}" limit t)
      (let* ((run (match-string-no-properties 0))
             (beg (match-beginning 0))
             (sign (string-match "!=\\|<=\\|>=" run))
             (adjacent (carve--adjacent-arrow-prefix run)))
        (cond
         ((member run carve--arrows)
          (set-match-data (list beg (+ beg (length run))
                                beg (+ beg (length run))))
          (throw 'found t))
         (adjacent
          (goto-char (+ beg (length adjacent)))
          (set-match-data (list beg (point) beg (point)))
          (throw 'found t))
         ((and sign
               (not (string-match-p "[<>=!]" (substring run 0 sign)))
               (not (string-match-p "[<>=!]" (substring run (+ sign 2)))))
          (set-match-data (list (+ beg sign) (+ beg sign 2)
                                (+ beg sign) (+ beg sign 2)))
          (throw 'found t)))))
    nil))

(defun carve--fontify-hyphen-run (limit)
  "Search for a converting hyphen run between point and LIMIT.

A HYPHEN RUN OPENING A WORD AFTER WHITESPACE IS A FLAG, NOT A DASH
\(markup-carve/carve#1443\): whitespace or start-of-line before the run and
a non-whitespace character after it means the run stays literal, which is
what keeps `git log --oneline\' a flag.  Every other position converts, and
the LENGTH decides into what - which this does not need to know, because
the em dash and the en dash are the same face.

The guard is why this is a function: it is a condition on both sides of the
run at once, and an Emacs regexp has no lookaround to spell it with."
  (catch 'done
    (while (re-search-forward carve--hyphen-run-re limit t)
      (let* ((beg (match-beginning 1))
             (end (match-end 1))
             (before (if (> beg (point-min)) (char-before beg) ?\n))
             (after (char-after end))
             (space-before (memq before '(?\s ?\t ?\n ?\xa0)))
             (word-after (and after (not (memq after '(?\s ?\t ?\n ?\xa0))))))
        (goto-char end)
        (unless (or (and space-before word-after)
                    (and (eq before ?<)
                         (not (eq (char-before (1- beg)) ?\\)))
                    (eq after ?>))
          (set-match-data (list beg end beg end))
          (throw 'done t))))
    nil))

(defun carve--include-skip-quoted-run (bound)
  "Move past the quoted run point is on, and return non-nil, or return nil.
BOUND is the last position the run may reach.  A backslash escapes the
next character and the run never crosses a line break, so an UNTERMINATED
quote skips nothing and leaves point where it was - which is what keeps
the closer of a malformed directive at the first `}}'."
  (let ((quote (char-after)))
    (when (memq quote '(?\" ?\'))
      (let ((pos (1+ (point)))
            (close nil))
        (while (and (not close) (< pos bound))
          (let ((c (char-after pos)))
            (cond ((eq c ?\n) (setq pos bound))
                  ((eq c ?\\) (setq pos (+ pos 2)))
                  ((eq c quote) (setq close (1+ pos)))
                  (t (setq pos (1+ pos))))))
        (when close
          (goto-char close)
          t)))))

(defun carve--fontify-include (limit)
  "Search for a reserved include directive between point and LIMIT.
Group 1 is `{{', 2 the pad, 3 the path, 4 the tail the anchored matchers
below search, and 5 the closing `}}'.

THE CLOSER IS THE FIRST `}}' OUTSIDE A QUOTED RUN, and a quoted run may
contain the pair (markup-carve/carve#2013).  This replaces a regexp whose
tail was `(one-or-more (not (in \"}\" ?\\n)))': it could not span a `}' at
all, so the directive ended at the first pair after the path and the
option value's own rx, which does admit the pair, never got the chance -
it is anchored INSIDE the tail those bounds produced.

WHY A FUNCTION AND NOT A WIDER REGEXP.  Saying it in one Emacs regexp
needs a quoted run and a bare quote as alternatives of the same repeated
group, and Emacs has no lookahead, no atomic group and no possessive
quantifier to decide between them.  A quote would then be both an opener
and an ordinary character at every position, and a directive with no
closer on the line makes the engine try both - the exponential shape the
ruling warns about.  A left-to-right scan decides at the quote, once, and
never revisits it, which is also how the code-span matcher above earns
its place."
  (catch 'done
    (while (search-forward "{{" limit t)
      (if (save-excursion (goto-char (- (point) 2))
                          (looking-at carve--snippet-use-re))
          ;; A snippet use is no directive: leave it to its own keyword.
          (goto-char (match-end 0))
        (let* ((open-beg (- (point) 2))
               (open-end (point))
               (bound (min limit (line-end-position)))
               (pad-end (progn (skip-chars-forward " \t" bound) (point)))
               (path-beg (point))
               (path-end nil))
          (when (> pad-end open-end)
            (if (eq (char-after) ?\")
                (when (carve--include-skip-quoted-run bound)
                  (setq path-end (point)))
              (let ((c (char-after)))
                (when (and c (not (memq c '(?# ?@ ?} ?\" ?\s ?\t ?\n))))
                  (forward-char 1)
                  (skip-chars-forward "^#@} \t\n" bound)
                  (setq path-end (point))))))
          (if (not path-end)
              (goto-char open-end)
            (let ((tail-beg (point))
                  (close nil)
                  (stop nil))
              (while (and (not close) (not stop) (< (point) bound))
                (cond
                 ((eq (char-after) ?\})
                  ;; A `}' outside a quoted run ends the tail: either it opens
                  ;; the closer, or this candidate is not a directive at all -
                  ;; the bound the regexp had, kept deliberately.
                  (if (and (eq (char-after (1+ (point))) ?\})
                           (> (point) tail-beg))
                      (setq close (point))
                    (setq stop t)))
                 ((carve--include-skip-quoted-run bound))
                 (t (forward-char 1))))
              (if (not close)
                  (goto-char open-end)
                (let ((end (+ close 2)))
                  (goto-char end)
                  (set-match-data (list open-beg end
                                        open-beg open-end
                                        open-end pad-end
                                        path-beg path-end
                                        tail-beg close
                                        close end))
                  (throw 'done t))))))))
    nil))

(defun carve--in-fence-body-p (pos)
  "Return non-nil if POS already belongs to a fontified opaque block."
  (get-text-property pos 'carve-fence-body))

(defun carve--search-outside-attributes (open limit)
  "Search for the string OPEN before LIMIT and step over attribute blocks.
A delimiter in a value pairs with nothing (C2-I-036)."
  (let ((re (concat (regexp-quote open) "\\|{")) found)
    (while (and (not found) (re-search-forward re limit t))
      (if (equal (match-string-no-properties 0) open)
          (setq found (point))
        (goto-char (or (carve--attribute-run-end (match-beginning 0) limit)
                       (match-end 0)))))
    found))

(defun carve--fontify-code-span (limit)
  "Search for a verbatim backtick run between point and LIMIT.
Group 1 is the whole span, its delimiter runs included.

A RUN OF N BACKTICKS IS CLOSED BY A RUN OF EXACTLY N.  The regexp this
replaces could not say that - it matched one backtick, a body of
non-backticks, and one backtick - so `a \\=``x *b* y\\=`` z\\=' was paired ONE
CHARACTER IN: the span ran from the SECOND backtick of the opener to the
third of the closer, and a payload that reached either seam was coloured as
markup.

AN UNPARTNERED RUN IS TEXT (C2-I-017), and the search goes on right after it:
the engine renders `a \\=`x *b* y\\=' with a literal backtick and a bold run."
  (catch 'done
    (while (carve--search-outside-attributes "`" limit)
      (let* ((beg (1- (point)))
             (open-end (progn (skip-chars-forward "`" limit) (point)))
             (len (- open-end beg))
             ;; A RUN OF THREE OR MORE THAT OPENS ITS LINE IS A BLOCK
             ;; DELIMITER, and belongs to `carve--fontify-fenced-blocks'.
             ;; Without this the CLOSER of a fenced block read as an inline
             ;; opener with no partner, and the prose after a closed block
             ;; came back as code.
             (delimiter (and (>= len 3)
                             (save-excursion
                               (beginning-of-line)
                               (and (looking-at carve--verbatim-fence-re)
                                    (= (match-beginning 1) beg)
                                    (carve--fence-line-opens-p)))))
             ;; An odd run of backslashes escapes the first backtick, and
             ;; the rest of the run opens nothing either: `\`x`' is text.
             (escaped (save-excursion
                        (goto-char beg)
                        (/= 0 (logand 1 (skip-chars-backward "\\\\"))))))
        (unless (or delimiter escaped (carve--in-fence-body-p beg))
          (let* ((verse (save-match-data (carve--owning-line-block beg)))
                 (paragraph (if verse
                                (min limit (line-end-position))
                              (carve--prose-end limit)))
                 (close (carve--closing-backtick-run open-end paragraph len))
                 (end (and close (min limit (+ close len)))))
            (when close
              (goto-char end)
              (set-match-data (list beg end beg end))
              (throw 'done t))))))
    nil))

(defun carve--fontify-delimited-run (open close min-content limit)
  "Search for a run from OPEN to CLOSE between point and LIMIT.
Group 1 is the whole run, delimiters included.  MIN-CONTENT is the fewest
characters the payload may hold, which is one where an empty brace pair is
text rather than an empty construct (markup-carve/carve#1447).

A RUN MAY CROSS A SOFT LINE BREAK.  Both callers delimit a comment inside one
PARAGRAPH, not inside one line, and a `not-newline\\=' body left the second half
of `a {% x\\=' + newline + `*b* %} z\\=' live: the emphasis inside a run that
renders nothing came back bold."
  (catch 'done
    (while (carve--search-outside-attributes open limit)
      (let* ((beg (- (point) (length open)))
             (paragraph (carve--prose-end limit))
             (end (save-excursion
                    (goto-char (+ (point) min-content))
                    (and (<= (point) paragraph)
                         (search-forward close paragraph t)))))
        (when end
          (goto-char end)
          (set-match-data (list beg end beg end))
          (throw 'done t))))
    nil))

(defun carve--fontify-braced-comment (limit)
  "Search for a `{% ... %}\\=' comment between point and LIMIT."
  (carve--fontify-delimited-run "{%" "%}" 0 limit))

(defun carve--fontify-editorial-comment (limit)
  "Search for a `{# ... #}\\=' editorial comment between point and LIMIT."
  (carve--fontify-delimited-run "{#" "#}" 1 limit))

;;;; Table rows

(defconst carve--table-line-re
  (rx line-start (zero-or-more (in " \t"))
      (zero-or-more ">" " " (zero-or-more (in " \t")))
      (group (in "|+")))
  "The start of a table row or a continuation row, after its quote markers.")

(defun carve--table-start ()
  "Return the first pipe or the `+\\=' of a possible row on this line, or nil.
Point is at the start of the line.  A row may stand behind a list marker."
  (if (looking-at carve--table-line-re)
      (match-beginning 1)
    (carve--item-table-start)))

(defconst carve--table-attributes-rx
  (let ((item (carve--attribute-item-form "" "|")))
    `(seq (zero-or-more " ") ,item (zero-or-more (one-or-more " ") ,item)
          (zero-or-more " ")))
  "The `rx' form of an attribute list in a cell, where a pipe is escaped.")

(defconst carve--table-alignment-re
  (rx-to-string
   `(seq "{" (or (seq (in "<>~") (opt (in "^~v"))) (seq "?" (in "^~v")))
         (or ,carve--table-attributes-rx (zero-or-more " "))
         "}"))
  "A brace block that starts with a cell alignment.")

(defconst carve--table-cell-attributes-re
  (rx-to-string `(one-or-more "{" ,carve--table-attributes-rx "}") t)
  "The attribute blocks of a cell, behind its alignment.")

(defconst carve--table-cell-blocks-re
  (rx-to-string
   `(seq (opt (regexp ,carve--table-alignment-re))
         (zero-or-more "{" ,carve--table-attributes-rx "}")
         (zero-or-more (in " \t")))
   t)
  "The alignment and the attribute blocks at the start of a cell.")

(defconst carve--table-cell-re
  (concat carve--table-cell-blocks-re "\\([<^]\\)[ \t]*|")
  "A cell that holds nothing but a span marker, after its pipe.")

(defun carve--table-next-pipe (limit)
  "Move past the next pipe before LIMIT that ends a cell; nil when none is left.
An escaped pipe and a pipe in a backtick run are cell content."
  (catch 'pipe
    (while (re-search-forward "[\\`|]" limit t)
      (pcase (char-before)
        (?| (throw 'pipe (point)))
        (?\\ (when (< (point) limit) (forward-char 1)))
        (_ (let* ((len (1+ (skip-chars-forward "`" limit)))
                  (close (carve--closing-backtick-run (point) limit len)))
             (when close (goto-char (+ close len)))))))
    nil))

(defun carve--table-closing-pipe (tail)
  "Return the end of the first pipe after point's character before TAIL, or nil."
  (save-excursion
    (let ((eol (line-end-position)))
      (forward-char 1)
      (catch 'end
        (while (carve--table-next-pipe eol)
          (when (looking-at tail) (throw 'end (point))))))))

(defun carve--table-row-end ()
  "Return the end of the last pipe of the table row at point, or nil.
Point is on the first pipe, or on the `+\\=' of a continuation row."
  (let ((more (eq (char-after) ?+)))
    (and (if more
             (carve--table-continuation-p)
           (looking-at carve--table-row-re))
         (carve--table-closing-pipe
          (if more "[ \t]*$" carve--table-row-tail-re)))))

(defconst carve--table-candidate-re
  (concat carve--table-line-re "\\|" carve--item-line-re "\\|"
          carve--body-line-re)
  "The start of a line that may hold a table row.")

(defun carve--fontify-table-row (limit)
  "Search for a table row between point and LIMIT.
Group 1 is the `+\\=' of a continuation row, group 2 runs to the last pipe."
  (catch 'row
    (while (re-search-forward carve--table-candidate-re limit t)
      (let* ((beg (save-excursion (beginning-of-line) (carve--table-start)))
             (more (and beg (eq (char-after beg) ?+)))
             (end (and beg (save-match-data (carve--table-row-p)))))
        (if (not end)
            (forward-line 1)
          (set-match-data (list beg end (and more beg) (and more (1+ beg))
                                (if more (1+ beg) beg) end))
          (goto-char end)
          (throw 'row t))))
    nil))

(defconst carve--table-head-mark-re "=[ \t|<>?{~]"
  "The mark of a header cell, behind its pipe.")

(defvar-local carve--table-merge-cache nil
  "The tables read so far, as (TICK . TABLE).
TABLE maps the start of a row to the pipes of its merged cells.")

(defun carve--table-continues-p ()
  "Return the start of the row above when this row belongs to the same table.
Point is at the start of a table row.  Comment lines may stand between them."
  (let ((depth (carve--quote-depth))
        (pipe (and (looking-at carve--table-line-re) (match-beginning 1)))
        (start (point)))
    (when pipe
      (save-excursion
        (let (moved)
          (while (and (setq moved (zerop (forward-line -1)))
                      (looking-at
                       "[ \t]*\\(?:> [ \t]*\\)*%%\\(?:[^%]\\|$\\)")))
          (and moved
               (= depth (carve--quote-depth))
               (carve--table-row-p)
               (or (<= (- (carve--table-start) (point)) (- pipe start))
                   (carve--table-owner-continues-p start))
               (point)))))))

(defun carve--table-owner-continues-p (pos)
  "Non-nil when the line at POS stands in the container of the table above."
  (let ((owned t))
    (carve--ask-hosts
     pos (lambda (state pad)
           (unless (>= pad (or (carve--body-column-at state) 0))
             (setq owned nil))))
    owned))

(cl-defstruct (carve--cell (:constructor carve--cell (pipe header mark)))
  "A table cell: its PIPE, whether it is a HEADER, and its span MARK or nil.
OWNER is the cell it merges into or itself, SPAN the columns an owner takes and
COVERED non-nil when the owner stands in a row above."
  pipe header mark owner (span 1) covered)

(defun carve--table-read-cells ()
  "Return the cells of the table row at point, which is at its line start."
  (save-excursion
    (let ((end (carve--table-row-p)) cells)
      (goto-char (carve--table-start))
      ;; The `+\=' of a continuation row opens its first cell.
      (when (eq (char-after) ?+) (push (carve--cell nil nil nil) cells))
      (while (and (carve--table-next-pipe end) (< (point) end))
        (let* ((pipe (1- (point)))
               (header (and (looking-at carve--table-head-mark-re)
                            (progn (forward-char 1) t))))
          (push (carve--cell pipe header
                             (and (looking-at carve--table-cell-re)
                                  (char-after (match-beginning 1))))
                cells)))
      (nreverse cells))))

(defun carve--table-append-cells (row more)
  "Return ROW with the cells of the continuation row MORE past its last one.
They are header cells when all of ROW are (C2-B-176)."
  (let ((header (seq-every-p #'carve--cell-header row)))
    (append row (mapcar (lambda (_) (carve--cell nil header nil))
                        (seq-drop more (length row))))))

(defun carve--table-read-rows ()
  "Return the rows of the table below point, as (START . CELLS).
Point is on the first row."
  (save-excursion
    (let ((rows (list (cons (point) (carve--table-read-cells))))
          (last (point)))
      (while (and (zerop (forward-line 1)) (not (eobp))
                  (or (looking-at "[ \t]*\\(?:> [ \t]*\\)*%%\\(?:[^%]\\|$\\)")
                      (and (carve--table-row-p)
                           (eql (carve--table-continues-p) last))))
        (when (carve--table-row-p)
          (setq last (point))
          (if (carve--table-more-cells-p)
              (setcdr (car rows) (carve--table-append-cells
                                  (cdar rows) (carve--table-read-cells)))
            (push (cons last (carve--table-read-cells)) rows))))
      (nreverse rows))))

(defun carve--table-own-line-p ()
  "Non-nil when only quote markers stand before the table row at point."
  (save-excursion
    (beginning-of-line)
    (looking-at-p carve--table-line-re)))

(defun carve--container-content ()
  "Move behind the item, description and footnote markers of this line.
Point is behind its quote markers.  Return the column of the last marker, or
nil when there is none.  What it opens takes the lines indented past it."
  (let ((body (carve--body-line-content)) item column)
    (when body
      (setq column (carve--source-column))
      (goto-char body))
    (while (setq item (carve--item-marker-at-point))
      (setq column (carve--source-column))
      (goto-char (nth 3 item))
      (skip-chars-forward " \t"))
    column))

(defun carve--table-attribute-lines ()
  "Return the attribute blocks above the table whose first row is at point.
Each line is a string, the nearest one first.  Comments may stand between."
  (let ((depth (carve--quote-depth)) lines top
        (column (save-excursion
                  (looking-at carve--table-line-re)
                  (goto-char (match-beginning 1))
                  (carve--source-column))))
    (save-excursion
      (while (and (not (eq top 'item))
                  (zerop (forward-line -1))
                  (= depth (carve--quote-depth))
                  (save-excursion
                    (let ((start (point)) marker)
                      (looking-at "[ \t]*\\(?:> [ \t]*\\)*")
                      (goto-char (match-end 0))
                      (setq marker (carve--container-content))
                      (cond
                       ((and marker (<= column marker)) nil)
                       ((looking-at (concat "\\(" carve--attribute-run-re "\\)[ \t]*$"))
                        (push (match-string-no-properties 1) lines)
                        (setq top (if marker 'item start)))
                       (t (and (not marker)
                               (looking-at "%%\\(?:[^%]\\|$\\)"))))))))
      ;; Directly under text the first of them is text, and so are the others.
      (and lines
           (or (eq top 'item)
               (progn (goto-char top) (not (carve--paragraph-state))))
           (nreverse lines)))))

(defun carve--attribute-value (key blocks)
  "Return the last value of KEY in the attribute BLOCKS, a string, or nil.
A key without a value has the empty one, and case does not count."
  (let ((pos 0) value)
    (while (string-match
            (rx (or (seq (group (in "a-zA-Z_") (zero-or-more (in "a-zA-Z0-9_-")))
                         (opt "="
                              (or (seq "\"" (group (zero-or-more (or (seq "\\" not-newline)
                                                                     (not (in "\"\\"))))) "\"")
                                  (seq "'" (group (zero-or-more (or (seq "\\" not-newline)
                                                                    (not (in "'\\"))))) "'")
                                  (group (zero-or-more (not (in " }")))))))
                    (one-or-more (not (in " {}")))))
            blocks pos)
      (setq pos (match-end 0))
      (when (and (match-beginning 1)
                 (string-equal (downcase (match-string 1 blocks)) key))
        (setq value (or (match-string 2 blocks) (match-string 3 blocks)
                        (match-string 4 blocks) ""))))
    value))

(defun carve--table-count (lines key)
  "Return the row count of KEY in the attribute LINES, the nearest one first."
  (let ((value (seq-some (lambda (line) (carve--attribute-value key line)) lines)))
    (cond ((null value) nil)
          ((string-empty-p value) 1)
          ((string-match-p "\\`[0-9]+\\'" value) (string-to-number value)))))

(defun carve--table-body-counts (lines)
  "Return the row counts of `body-rows' in the attribute LINES."
  (let ((value (seq-some (lambda (line) (carve--attribute-value "body-rows" line))
                         lines)))
    (and value
         (string-match-p "\\`[ \t]*[0-9]+\\(?:[ \t]*,[ \t]*[0-9]+\\)*[ \t]*\\'" value)
         (mapcar #'string-to-number (split-string value "," t)))))

(defun carve--table-head-row-p (cells above)
  "Non-nil when CELLS, the row below the row ABOVE, are all header cells.
A mark that joins a cell is part of that cell (C2-B-174)."
  (let ((column 0) header plain)
    (dolist (cell cells)
      (let ((upper (nth column above)))
        (cond ((carve--cell-header cell) (setq header t))
              ((and (eq (carve--cell-mark cell) ?<) (> column 0)))
              ((and (eq (carve--cell-mark cell) ?^) upper
                    (= 1 (carve--cell-span (carve--cell-owner upper)))))
              (t (setq plain t))))
      (setq column (1+ column)))
    (and header (not plain))))

(defun carve--table-merge-row (cells above)
  "Set the owners of CELLS and return the pipes of those that merge.
ABOVE is the row above in the same group, or nil (C2-B-172)."
  (let (left pipes)
    (dolist (cell cells)
      (let* ((upper (pop above))
             (owner (pcase (carve--cell-mark cell)
                      (?< (and left (not (carve--cell-covered left))
                               (carve--cell-owner left)))
                      (?^ (and upper
                               (= 1 (carve--cell-span (carve--cell-owner upper)))
                               (carve--cell-owner upper))))))
        (setf (carve--cell-owner cell) (or owner cell))
        (when owner
          (push (carve--cell-pipe cell) pipes)
          (if (eq (carve--cell-mark cell) ?^)
              (setf (carve--cell-covered cell) t)
            (setf (carve--cell-span owner) (1+ (carve--cell-span owner)))))
        (setq left cell)))
    pipes))

(defun carve--table-body-starts (first last counts)
  "Return the first row of each body from row FIRST to LAST.
COUNTS are the values of `body-rows', which have to add up to all of them."
  (let ((row first))
    (and (= (apply #'+ counts) (- last first))
         (mapcar (lambda (count) (setq row (+ row count))) counts))))

(defun carve--table-merge (rows cache)
  "Record the merged cells of ROWS, the table at point, in CACHE."
  (let* ((total (length rows))
         (lines (and (carve--table-own-line-p) (carve--table-attribute-lines)))
         (head (carve--table-count lines "header-rows"))
         (tail (or (carve--table-count lines "footer-rows") 0))
         (index 0) (open t) foot above starts)
    (dolist (row rows)
      (let ((header (if head (< index head)
                      (and open (carve--table-head-row-p (cdr row) above)))))
        (when (and open (not header))
          ;; The head takes its rows before the foot does.
          (setq foot (max index (- total tail))
                starts (carve--table-body-starts
                        index foot (carve--table-body-counts lines))
                above nil))
        (when (or (eql index foot) (memql index starts))
          (setq above nil))
        (setq open header)
        (puthash (car row) (or (carve--table-merge-row (cdr row) above) 'none)
                 cache)
        (setq above (cdr row) index (1+ index))))))

(defun carve--table-change-start ()
  "Return the start of the changed table when its row counts reach upwards.
The last rows of a table with `footer-rows' or `body-rows' decide how the
rows above them are grouped.  Forget the change and return nil elsewhere."
  (prog1 (carve--save-widened
           (goto-char (min carve--table-change (point-max)))
           (beginning-of-line)
           (let ((case-fold-search t) top)
             (while (and (zerop (forward-line -1))
                         (looking-at-p ".*\\(?:|\\|%%\\|}[ \t]*$\\)"))
               (when (save-excursion
                       (re-search-forward "\\(?:footer\\|body\\)-rows"
                                          (line-end-position) t))
                 (setq top (point))))
             top))
    (setq carve--table-change nil)))

(defun carve--table-merged-cells ()
  "Return the pipes of the cells that a span mark merges in the row at point."
  (carve--save-widened
    (beginning-of-line)
    (let ((tick (buffer-chars-modified-tick)) (row (point)) pipes)
      (unless (eql tick (car carve--table-merge-cache))
        (setq carve--table-merge-cache (cons tick (make-hash-table))))
      (unless (gethash row (cdr carve--table-merge-cache))
        (let (above)
          (while (setq above (carve--table-continues-p)) (goto-char above)))
        (carve--table-merge (carve--table-read-rows)
                            (cdr carve--table-merge-cache)))
      (setq pipes (gethash row (cdr carve--table-merge-cache)))
      (and (listp pipes) pipes))))

(defun carve--table-more-cells-p ()
  "Non-nil when the table row at point is a continuation row."
  (save-excursion
    (beginning-of-line)
    (and (looking-at carve--table-line-re)
         (eq (char-after (match-beginning 1)) ?+))))

(defun carve--fontify-table-mark (limit)
  "Search for the next cell pipe of a table row between point and LIMIT.
Group 1 is the pipe with its header mark and alignment, group 2 a lone span
marker in the cell it opens, group 3 the attribute blocks of that cell."
  (when (carve--table-next-pipe limit)
    (let ((beg (1- (point))) (end (point)) (span (list nil nil)) attributes)
      (when (and (< (point) limit)
                 (not (carve--table-more-cells-p)))
        (when (looking-at carve--table-head-mark-re)
          (forward-char 1))
        (when (and (memq beg (carve--table-merged-cells))
                   (looking-at carve--table-cell-re))
          (setq span (list (match-beginning 1) (match-end 1))))
        (when (looking-at carve--table-alignment-re)
          (goto-char (match-end 0)))
        (setq end (point))
        (when (looking-at carve--table-cell-attributes-re)
          (setq attributes (list (point) (match-end 0)))
          (goto-char (match-end 0))))
      (set-match-data (append (list beg (point) beg end) span attributes))
      t)))

;; A bare delimiter never pairs across a link destination or an autolink
;; (PART 9 S9 E2a), so the bare emphasis rules step over both whole.

(defun carve--link-tail-end (pos limit)
  "Return the end of a `(dest)\\=' or `(dest \"title\")\\=' tail at POS, or nil.
Do not look past LIMIT.  Parentheses balance to any depth;
`\\\\(\\=', `\\\\)\\=' and `\\\\\\\\\\=' are the only destination escapes, and a
title is one space away."
  (save-excursion
    (goto-char pos)
    (when (eq (char-after) ?\()
      (forward-char 1)
      (let ((depth 0))
        (while (and (< (point) limit)
                    (let ((c (char-after)))
                      (cond
                       ((and (eq c ?\\)
                             (memq (char-after (1+ (point))) '(?\( ?\) ?\\)))
                        (forward-char 2) t)
                       ((eq c ?\() (setq depth (1+ depth)) (forward-char 1) t)
                       ((and (eq c ?\)) (> depth 0))
                        (setq depth (1- depth)) (forward-char 1) t)
                       ((memq c '(?\) ?\s ?\t ?\n)) nil)
                       (t (forward-char 1) t)))))
        (when (and (= depth 0) (< (point) limit))
          (when (and (eq (char-after) ?\s)
                     (memq (char-after (1+ (point))) '(?\" ?')))
            (let ((q (char-after (1+ (point)))))
              (forward-char 2)
              (while (and (< (point) limit)
                          (not (memq (char-after) (list q ?\n))))
                (forward-char (if (and (eq (char-after) ?\\)
                                       (eq (char-after (1+ (point))) q))
                                  2 1)))
              (when (eq (char-after) q) (forward-char 1))))
          (and (< (point) limit) (eq (char-after) ?\))
               (1+ (point))))))))

(defun carve--link-end (pos limit)
  "Return the end of an inline link or image starting at POS, or nil.
Do not look past LIMIT."
  (save-excursion
    (goto-char pos)
    (when (eq (char-after) ?!) (forward-char 1))
    (when (and (eq (char-after) ?\[)
               (save-excursion (search-forward "](" limit t)))
      (forward-char 1)
      (let ((depth 0) close)
        (while (and (not close) (< (point) limit))
          (let ((c (char-after)))
            (cond
             ((eq c ?\\) (forward-char (min 2 (- limit (point)))))
             ((eq c ?`)
              (let* ((beg (point))
                     (len (progn (skip-chars-forward "`" limit) (- (point) beg)))
                     (end (carve--closing-backtick-run (point) limit len)))
                (when end (goto-char (+ end len)))))
             ((eq c ?\[) (setq depth (1+ depth)) (forward-char 1))
             ((eq c ?\])
              (if (= depth 0) (setq close (point))
                (setq depth (1- depth)) (forward-char 1)))
             (t (forward-char 1)))))
        (and close (carve--link-tail-end (1+ close) limit))))))

(defun carve--url-char-p (c)
  "Non-nil when C may appear in an autolink URL."
  (and c
       (if (< c 128)
           (or (<= ?a c ?z) (<= ?A c ?Z) (<= ?0 c ?9)
               (memq c (string-to-list "-._~:/?#[]@!$&'()*+,;=%")))
         (not (or (<= #x80 c #x9f) (eq c #x85)
                  (memq (get-char-code-property c 'general-category)
                        '(Zs Zl Zp Cf)))))))

(defun carve--autolink-end (pos limit)
  "Return the end of a URL or email autolink starting at POS, or nil.
Do not look past LIMIT."
  (save-excursion
    (goto-char pos)
    (cond
     ((looking-at (rx "<" (in "a-zA-Z") (zero-or-more (in "a-zA-Z0-9+.-")) ":"))
      (goto-char (match-end 0))
      (let ((beg (point)))
        (while (and (< (point) limit) (carve--url-char-p (char-after))
                    (not (eq (char-after) ?>)))
          (forward-char 1))
        (and (> (point) beg) (< (point) limit) (eq (char-after) ?>)
             (1+ (point)))))
     ((looking-at (rx "<" (one-or-more (in alpha digit "._+-")) "@"
                      (one-or-more (one-or-more (in alpha digit "_-")) ".")
                      (one-or-more alpha) ">"))
      (and (<= (match-end 0) limit) (match-end 0))))))

(defun carve--fontify-autolink (limit)
  "Search for an autolink that is not escaped between point and LIMIT."
  (let (found)
    (while (and (not found) (search-forward "<" limit t))
      (let* ((beg (1- (point)))
             (end (and (zerop (% (save-excursion
                                   (goto-char beg)
                                   (skip-chars-backward "\\\\"))
                                 2))
                       (carve--autolink-end beg (line-end-position)))))
        (when end
          (goto-char end)
          (set-match-data (list beg end beg end))
          (setq found t))))
    found))

(defun carve--attribute-run-end (pos limit)
  "Return the end of the attribute blocks starting at POS, or nil.
Do not look past LIMIT.  A pipe that ends a table cell cuts the braces apart."
  (save-match-data
    (save-excursion
      (goto-char pos)
      (let ((end (and (looking-at carve--attribute-run-re) (match-end 0))))
        (and end
             (<= end limit)
             (not (carve--escaped-p pos))
             (not (and (search-forward "|" end t)
                       (progn (goto-char pos) (carve--table-next-pipe end))
                       (progn (beginning-of-line) (carve--table-row-p))))
             end)))))

(defun carve--opaque-end (pos limit)
  "Return the end of a link, image, autolink or attribute run at POS, or nil.
Do not look past LIMIT."
  (pcase (char-after pos)
    ((or ?\[ ?!) (carve--link-end pos limit))
    (?< (carve--autolink-end pos limit))
    (?{ (carve--attribute-run-end pos limit))))

(defun carve--prefix-at-p (string pos end)
  "Return non-nil when STRING begins at POS and ends by END."
  (and (<= (+ pos (length string)) end)
       (string= string (buffer-substring-no-properties pos (+ pos (length string))))))

(defvar-local carve--opaque-spans-cache nil
  "Opaque spans per line range, as (TICK . TABLE) keyed on (BOL . EOL).
The six bare emphasis rules each walk the same lines, so every range is
computed once per buffer state rather than once per rule.")

(defun carve--opaque-spans (bol eol)
  "Return a table from START to END of each opaque construct in BOL..EOL."
  (let ((tick (buffer-chars-modified-tick)))
    (unless (eq tick (car carve--opaque-spans-cache))
      (setq carve--opaque-spans-cache (cons tick (make-hash-table :test #'equal))))
    (let ((key (cons bol eol)))
      (or (gethash key (cdr carve--opaque-spans-cache))
          (let ((pos bol) (spans (make-hash-table)))
            (while (< pos eol)
              (let ((end (carve--opaque-end pos eol)))
                (if end
                    (progn (puthash pos end spans) (setq pos end))
                  (setq pos (1+ pos)))))
            (puthash key spans (cdr carve--opaque-spans-cache)))))))

(defconst carve--emphasis-faces
  '(carve-bold-face carve-italic-face carve-underline-face carve-strike-face
    carve-highlight-face carve-bold-italic-face)
  "Faces an emphasis run may enclose: `/it *b* it/' is italic around bold.")

(defun carve--emphasis-face-p (face)
  "Non-nil when FACE is only emphasis faces."
  (if (listp face)
      (and face (seq-every-p (lambda (f) (memq f carve--emphasis-faces)) face))
    (memq face carve--emphasis-faces)))

(defun carve--closer-at-p (close pos eol)
  "Return non-nil when CLOSE at POS closes a run.
It must follow a non-space and precede no word, and fit before EOL."
  (and (carve--prefix-at-p close pos eol)
       (not (memq (char-before pos) '(?\s ?\t ?\n)))
       (let ((after (char-after (+ pos (length close)))))
         (not (and after (memq (get-char-code-property after 'general-category)
                               '(Lu Ll Lt Lm Lo Nd Nl No)))))))

(defun carve--bare-run-on-line (open close from bol eol)
  "Return (BEG END JUMPS) for the first OPEN ... CLOSE run at FROM or later.
BOL and EOL bound the line (or the line and the next, see
`carve--fontify-bare-run'); JUMPS lists the stepped-over constructs and the
emphasis runs inside this one."
  (let ((spans (carve--opaque-spans bol eol))
        (pos from)
        found)
    (while (and (not found) (< pos eol))
      (let ((skip (gethash pos spans)))
        (cond
         (skip (setq pos skip))
         ((and (carve--prefix-at-p open pos eol)
               (or (= pos bol) (memq (char-before pos) '(?\s ?\t ?\n ?\( ?\[ ?{)))
               (not (memq (char-after (+ pos (length open))) '(?\s ?\t ?\n nil))))
          (let* ((body (+ pos (length open)))
                 (end body)
                 (dirty (text-property-not-all pos body 'face nil))
                 jumps)
            (while (and (< end eol) (not (carve--closer-at-p close end eol)))
              (let ((over (gethash end spans))
                    (face (get-text-property end 'face)))
                (cond
                 (over (push (cons end over) jumps) (setq end over))
                 ((and face (carve--emphasis-face-p face))
                  (push (cons end (1+ end)) jumps)
                  (setq end (1+ end)))
                 (t (when face (setq dirty t))
                    (setq end (1+ end))))))
            (cond
             ;; No closer before the end: none exists for any later opener
             ;; either, so the line is done.  This keeps a line full of
             ;; unclosed openers linear.
             ((>= end eol) (setq pos eol))
             ((= end body) (setq pos (1+ pos)))
             (t
              (setq end (+ end (length close)))
              (when (text-property-not-all (- end (length close)) end 'face nil)
                (setq dirty t))
              (if dirty
                  (setq pos end)
                (setq found (list pos end jumps)))))))
         (t (setq pos (1+ pos))))))
    found))

(defun carve--run-line-end ()
  "End of the line at point, or of the next one when it continues the paragraph."
  (save-excursion
    (let ((eol (line-end-position)))
      (if (and (zerop (forward-line 1))
               (not (eobp))
               (not (looking-at carve--blank-line-re))
               (not (looking-at carve--block-line-re)))
          (line-end-position)
        eol))))

(defun carve--fontify-bare-run (open close face limit)
  "Search for a bare OPEN ... CLOSE emphasis run between point and LIMIT.
Group 1 is the run.  Links, images and autolinks are stepped over whole, so
no opener starts inside one and no closer ends inside one.  A run over a
character an earlier rule painted is refused, except inside a stepped-over
construct, which keeps its own face with FACE prepended."
  (let (found)
    (while (and (not found) (< (point) limit))
      ;; A RUN MAY CROSS ONE LINE BREAK: the search reaches into the next line
      ;; when that line continues the paragraph.
      (setq found (carve--bare-run-on-line open close (point)
                                           (line-beginning-position)
                                           (carve--run-line-end)))
      (unless found
        (goto-char (min limit (1+ (line-end-position))))))
    (when found
      (pcase-let ((`(,beg ,end ,jumps) found))
        (dolist (jump jumps)
          (let ((p (car jump)))
            (while (< p (cdr jump))
              (let ((next (next-single-property-change p 'face nil (cdr jump))))
                (when (get-text-property p 'face)
                  (font-lock-prepend-text-property p next 'face face))
                (setq p next)))))
        (set-match-data (list beg end beg end))
        (goto-char end)
        t))))

(defun carve--fontify-label-comment (limit)
  "Search for a `%%' comment inside a bracket label between point and LIMIT.
Group 1 runs from the `%%' to the closing bracket.  The run must follow the
`[' or a space, the nearest bracket before it on the line must be an opener,
and a `]' must follow on the same line."
  (catch 'done
    ;; A space separates, a tab does not: `[a<TAB>%% b](u)' keeps its text.
    (while (re-search-forward "\\(?:\\[\\| \\)\\(%%\\)" limit t)
      (let ((beg (match-beginning 1)))
        (when (save-excursion
                (goto-char beg)
                (skip-chars-backward "^[]\n")
                (eq (char-before) ?\[))
          (let ((close (save-excursion
                         (goto-char beg)
                         (skip-chars-forward "^]\n")
                         (and (eq (char-after) ?\]) (point)))))
            (if (not close)
                ;; No `]' on the rest of the line: no later run closes either.
                (goto-char (min limit (line-end-position)))
              (set-match-data (list beg close beg close))
              (goto-char close)
              (throw 'done t))))))
    nil))

(defun carve--fontify-bold-italic-run (limit)
  "Search for a bare bold-italic run between point and LIMIT."
  (carve--fontify-bare-run "/*" "*/" 'carve-bold-italic-face limit))

(defun carve--fontify-bold-run (limit)
  "Search for a bare bold run between point and LIMIT."
  (carve--fontify-bare-run "*" "*" 'carve-bold-face limit))

(defun carve--fontify-italic-run (limit)
  "Search for a bare italic run between point and LIMIT."
  (carve--fontify-bare-run "/" "/" 'carve-italic-face limit))


;;;; Font-lock keywords

(defconst carve--inline-attribute-re
  (rx-to-string
   `(group "{" (or (seq (in ".#") (in "a-zA-Z_") (zero-or-more (in "a-zA-Z0-9_-")))
                   ,carve--language-item-rx)
           ;; An unquoted value that would hold a brace is left out here, so
           ;; a candidate never runs past the next brace of the line.
           (zero-or-more (seq (one-or-more " ") ,(carve--attribute-item-form "{")))
           (zero-or-more " ") "}"))
  "Regexp for an inline attribute block with a strict identifier start.
The first part is a class, an id or a language, and every part is valid
\(C2-I-034).")

(defun carve--symbol-ends-at-p (pos)
  "Return non-nil when a `:name:' symbol ends right before POS (C2-I-093).
No letter or digit stands before its opening colon, and that colon is
not escaped."
  (save-excursion
    (save-match-data
      (goto-char pos)
      (and (eq (char-before) ?:)
           (progn (backward-char)
                  (skip-chars-backward "a-zA-Z0-9_+-" (line-beginning-position))
                  (and (eq (char-before) ?:)
                       (looking-at (rx (or (in "a-zA-Z0-9+")
                                           (seq (in "a-zA-Z0-9+-")
                                                (zero-or-more (in "a-zA-Z0-9_+-"))
                                                (in "a-zA-Z0-9_+")))
                                       ":"))
                       (= (match-end 0) pos)))
           (progn (backward-char)
                  (not (carve--letter-or-number-p (char-before))))
           (zerop (% (- (point) (progn (skip-chars-backward "\\\\")
                                       (point)))
                     2))))))

(defun carve--inline-attribute-host-p (beg end)
  "Return non-nil when the attribute block from BEG to END has a host."
  (cond
   ((memq (char-before beg) '(?\] ?\) ?* ?/ ?_ ?~ ?= ?` ?\} ?>)))
   ;; A colon only as the end of a `:name:' symbol.
   ((eq (char-before beg) ?:) (carve--symbol-ends-at-p beg))
   ((carve--verse-line-p) nil)
   ;; The line-position hosts read the whole line, so only here.
   (t (let* ((prefix (buffer-substring-no-properties
                      (line-beginning-position) beg))
             (suffix (buffer-substring-no-properties end (line-end-position)))
             (bare (replace-regexp-in-string
                    "\\`[ \t]*\\(?:>[ \t]*\\)*" "" prefix))
             (marker "\\(?:[-*.]\\|[0-9]\\{1,9\\}[.)]\\|[a-zA-Z][.)]\\|[ivxlcdmIVXLCDM]+[.)]\\)"))
        (or (and (eq (char-before beg) ?|)
                 (string-match-p "\\`|" bare)
                 (string-match-p "\\`[ \t]*\\'" suffix))
            (string-match-p (concat "\\`" marker "\\'") bare)
            (and (string-match-p "\\`[ \t]*\\'" suffix)
                 (or (and (string-match-p ">" prefix)
                          (string-empty-p bare))
                     (string-match-p
                      (concat "\\`" marker "[ \t]+\\'") bare))))))))

(defun carve--fontify-inline-attribute (limit)
  "Find an inline attribute block glued to a possible inline element before LIMIT."
  (catch 'found
    (while (re-search-forward carve--inline-attribute-re limit t)
      (let ((beg (match-beginning 1))
            (data (match-data)))
        (if (carve--inline-attribute-host-p beg (match-end 1))
            (progn (set-match-data data) (throw 'found t))
          ;; A rejected block may hold a real one in a quoted value.
          (goto-char (1+ beg)))))
    nil))

(defun carve--fontify-literal-attributes (limit)
  "Search for an attribute block that is text between point and LIMIT.
Nothing in it is markup (C2-I-036), so it takes the face of the text around."
  (let (found)
    (while (and (not found) (search-forward "{" limit t))
      (let* ((beg (1- (point)))
             (face (get-text-property beg 'face))
             (end (and (or (null face) (carve--emphasis-face-p face)
                           (eq face 'carve-link-text-face))
                       (carve--attribute-run-end beg (line-end-position)))))
        (when end
          (when (< (next-single-property-change beg 'face nil end) end)
            (set-match-data (list beg end))
            (setq found t))
          (goto-char end))))
    found))

(defun carve--fontify-element-attributes (limit)
  "Search for an attribute run behind a fontified element between point and LIMIT.
A cross-reference, a raw inline, an include and an escape take none."
  (let (found)
    (while (and (not found) (search-forward "{" limit t))
      (let ((beg (1- (point))))
        (when (and (> beg (point-min))
                   (or (memq (char-before beg) '(?\] ?\) ?* ?/ ?` ?\} ?>))
                       (carve--symbol-ends-at-p beg))
                   ;; The label of a div opener is no element.
                   (not (memq (get-text-property (1- beg) 'face)
                              '(nil carve-link-text-face)))
                   (not (get-text-property beg 'face))
                   (save-excursion
                     (goto-char beg)
                     (and (looking-at carve--attribute-run-re)
                          (not (save-match-data
                                 (looking-back
                                  (rx (or (seq "</#" (one-or-more (not (in ">\n"))) ">")
                                          (seq "`{=" (one-or-more (in "a-zA-Z")) "}")
                                          "}}" "%}"
                                          (seq "<" (one-or-more digit) ">")
                                          (seq "\\" not-newline)))
                                  (line-beginning-position)))))))
          (goto-char (match-end 0))
          (setq found t))))
    found))

;;;; Description context

;; A `:' line is a description only below a term, so the decision reads the
;; lines above it.  (0.1's lone `+' continuation marker is text in 0.2,
;; U-014 to U-017.)

(defconst carve--cm-item-re
  "\\`[ \t]*\\(?:[-*]\\|[0-9]+[.)]\\|[A-Za-z][.)]\\|[ivxlcdmIVXLCDM]+[.)]\\|\\.\\)\\(?: \\|\\'\\)"
  "A list item line, as a string match.")


(defconst carve--cm-lookback 200
  "How many lines above a lone `+' are read first to find its container.
A walk that runs off the top of that window reads twice as many, up to the
start of the buffer.")

(defvar carve--cm-hit-top nil
  "Set when a walk ran off the top of the lines it was given.")

(defvar carve--cm-offsets nil
  "Buffer position of each line in the vector a walk was given.")

(defvar-local carve--cm-cache nil
  "(KEY . TABLE): walk verdicts by the `+' line a walk passed, and its state.
A walk upward from a `+' that reaches an earlier `+' at the same column has
the same verdict as a walk from there in the same state, so a long item with
many markers is read once instead of once per marker.")

(defun carve--cm-cache-table ()
  "The walk cache for the buffer as it is now."
  ;; Narrowing hides lines a walk reads, so it is part of the key too.
  (let ((tick (list (buffer-chars-modified-tick) (point-min) (point-max))))
    (unless (equal (car carve--cm-cache) tick)
      (setq carve--cm-cache (cons tick (make-hash-table :test #'equal))))
    (cdr carve--cm-cache)))

(defun carve--cm-blank (s)
  "Return non-nil when S is only whitespace."
  (string-match-p "\\`[ \t]*\\'" s))

(defun carve--cm-ind (s &optional full)
  "Return the indentation of S using tab stops from the FULL source line."
  (let* ((index 0)
         (prefix (if full (- (length full) (length s)) 0))
         (origin 0))
    (dotimes (i prefix)
      (setq origin (+ origin (if (= (aref full i) 9) (- 4 (% origin 4)) 1))))
    (let ((col origin))
    (while (and (< index (length s)) (memq (aref s index) '(32 9)))
      (setq col (+ col (if (= (aref s index) 9) (- 4 (% col 4)) 1))
            index (1+ index)))
      (- col origin))))

(defun carve--cm-depth (s)
  "Return (DEPTH . CONTENT) for line S: its quote markers and what follows."
  (let ((d 0))
    (while (string-match "\\`[ \t]*>\\(?: \\|\\'\\)" s)
      (setq d (1+ d) s (substring s (match-end 0))))
    (cons d s)))

(defun carve--cm-strip (s n)
  "Strip N quote markers from S; nil when it has fewer.
A marker takes its space or ends the line: `>>' and `>+' are no markers."
  (catch 'short
    (dotimes (_ n)
      (if (string-match "\\`[ \t]*>\\(?: \\|\\'\\)" s)
          (setq s (substring s (match-end 0)))
        (throw 'short nil)))
    s))

(defun carve--cm-content (line d)
  "LINE with D quote markers stripped, or nil when it is quoted less deep."
  (and (>= (car (carve--cm-depth line)) d) (carve--cm-strip line d)))


(defun carve--item-term-at-p (line column full)
  "Check for an item-hosted term at COLUMN in LINE within FULL source."
  (with-temp-buffer
    (insert full)
    (goto-char (- (point-max) (length line)))
    (setq column (+ column (carve--source-column)))
    (skip-chars-forward " \t")
    (while (and (not (looking-at ": "))
                (looking-at carve--fence-item-re)
                (carve--valid-body-prefix-p t))
      (goto-char (match-end 0))
      (skip-chars-forward " \t"))
    (and (= (carve--source-column) column) (looking-at ":: "))))

(defun carve--cm-term-above-p (lines j d c)
  "Non-nil when the `:' line J of LINES, D quotes deep, follows a term at C.
An earlier description at C has the same answer as this line, so its verdict
is reused from the walk cache."
  (let ((k (1- j)) (lazy nil) (blanks 0) (result 'walk) interrupted
        (table (and carve--cm-offsets (carve--cm-cache-table)))
        passed)
    (while (eq result 'walk)
      (let ((kc (if (< k 0)
                    (progn (setq carve--cm-hit-top t) nil)
                  (carve--cm-content (aref lines k) d))))
        (cond
         ((and (>= k 0) carve--cm-offsets
               (carve--opaque-start (aref carve--cm-offsets k)))
          (let ((start (carve--opaque-start (aref carve--cm-offsets k))))
            (while (and (> k 0) (> (aref carve--cm-offsets (1- k)) start))
              (setq k (1- k)))))
         ((null kc) (setq result nil))
         ;; A blank line above a lazy line ends the term before it.
         ((carve--cm-blank kc)
          (setq blanks (1+ blanks))
          (when (or lazy (>= blanks 3)) (setq result nil)))
         ((and carve--cm-offsets (carve--implicit-end-p (aref carve--cm-offsets k)))
          (setq result nil))
         ((> (carve--cm-ind kc (aref lines k)) c)
          (when (string-match-p (concat "\\`" carve--interrupter-line-re) kc)
            (setq interrupted t)))
         ((and carve--cm-offsets
               (save-excursion
                 (goto-char (- (+ (aref carve--cm-offsets k) (length (aref lines k))) (length kc)))
                 (skip-chars-forward " \t")
                 (carve--region-marker-p)))
          (setq result nil))
         ((< (carve--cm-ind kc (aref lines k)) c)
          (setq result (and (not interrupted) (carve--item-term-at-p kc c (aref lines k)))))
         ((string-match-p (concat "\\`" carve--interrupter-line-re) kc) (setq result nil))
         ((string-match-p "\\`[ \t]*:: +[^ \t]" kc)
          (setq result (not (or interrupted
                                (and carve--cm-offsets
                                     (save-excursion
                                       (goto-char (aref carve--cm-offsets k))
                                       (memq (carve--paragraph-state) '(para list))))
                                (and carve--cm-offsets
                                 (seq-some (lambda (region)
                                             (< (car region) (aref carve--cm-offsets k)
                                                (cdr region)))
                                           carve--verbatim-cache))))))
         ;; An earlier description answers for the run above it.
         ((string-match-p "\\`[ \t]*: " kc)
          (setq lazy nil interrupted nil)
          (when table
            (let* ((key (list 'term (aref carve--cm-offsets k) d c))
                   (hit (gethash key table 'none)))
              (if (eq hit 'none)
                  (push key passed)
                (setq result hit)))))
         ((string-match-p carve--cm-item-re kc) (setq result nil))
         (t (setq lazy t)))
        (unless (and kc (carve--cm-blank kc)) (setq blanks 0))
        (setq k (1- k))))
    (unless carve--cm-hit-top
      (dolist (key passed) (puthash key result table)))
    result))


(defun carve--cm-read-lines (fn below)
  "Call FN with the lines above point's line, that line, and BELOW more.
FN takes the line vector and the index of point's line.  The window grows
while FN runs off its top and the buffer has more."
  (save-excursion
    (beginning-of-line)
    (let ((here (point))
          (back carve--cm-lookback)
          result done)
      (while (not done)
        (let* ((start (progn (goto-char here) (forward-line (- back)) (point)))
               (end (progn (goto-char here) (forward-line below) (line-end-position)))
               (lines (vconcat (split-string
                                (buffer-substring-no-properties start end) "\n")))
               (pos start)
               (carve--cm-offsets
                (vconcat (mapcar (lambda (l) (prog1 pos (setq pos (+ pos (length l) 1))))
                                 lines))))
          (setq carve--cm-hit-top nil
                result (funcall fn lines (count-lines start here))
                done (or (not carve--cm-hit-top) (= start (point-min)))
                back (* 2 back))))
      result)))


(defun carve--description-line-p ()
  "Non-nil when the `:' line at point follows a term, as a description does.
Without one the line is paragraph text, inside a quote or out of it."
  (carve--cm-read-lines
   (lambda (lines i)
     (let ((dc (carve--cm-depth (aref lines i))))
       (or (string-match-p "\\`[ \t]*::" (cdr dc))
           (carve--cm-term-above-p lines i (car dc) (carve--cm-ind (cdr dc) (aref lines i))))))
   0))

(defun carve--fontify-description (re limit)
  "Search for RE before LIMIT where a `::' or `:' line opens a term or description."
  (let (found)
    (while (and (not found) (re-search-forward re limit t))
      (let ((data (match-data))
            (term (equal (match-string 1) "::")))
        (when (save-match-data
                (and (carve--description-line-p)
                     (carve--nesting-room-p 1)
                     ;; A term under text is text (U-004, U-009); a `:'
                     ;; line under a term's lazy line is still its description.
                     (not (memq (save-excursion (carve--paragraph-state))
                                (if term '(para list term) '(para list))))))
          (setq found t))
        (set-match-data data)))
    found))

(defconst carve--item-part-keyword
  '(carve--fontify-item-part
     (progn (goto-char (match-beginning 1)) (match-end 1))
     nil
     (1 'carve-list-marker-face nil t)
     (2 'carve-attribute-face nil t)
     (3 'carve-markup-face nil t)
     (4 'carve-blockquote-face nil t)
     (5 'carve-markup-face nil t)
     (6 'carve-heading-face nil t)
     (7 'carve-admonition-face nil t)
     (8 'carve-admonition-face nil t)
     (9 'carve-link-text-face nil t))
  "The anchored rule for the markers and blocks in group 1 of a line.")

(defconst carve-font-lock-keywords
  `(
    ;; Frontmatter and later metadata blocks: ---, ---toml, ---json ... ---
    ;; First, so that no later rule claims a part of the opaque body.
    (carve--fontify-metadata
     (0 'carve-frontmatter-face keep))

    ;; Code block, raw block, math block.
    ;; The fences, kept early so their bodies are not re-fontified by inline
    ;; rules.  Group 4 is the
    ;; `=FORMAT' token of a RAW block, which is what tells one from a code
    ;; block: its body reaches the output verbatim instead of escaped.  It is
    ;; a group of this matcher rather than a rule of its own so that it can
    ;; only ever fire on a real opener - a rule matching the same shape would
    ;; also match a fence-shaped LINE inside another block's verbatim body.
    (carve--fontify-fenced-blocks
     (1 'carve-code-face)
     (2 'carve-code-face keep)
     (2 (carve--fontify-fence-natively) nil t)
     (3 'carve-code-face)
     (4 'carve-attribute-face t)
     (5 'carve-attribute-face t))

    ;; Comment block: a `%%%' fence and everything between it and its closer.
    ;;
    ;; The syntax table already makes each FENCE line a comment; this is what
    ;; makes the BODY one.  Kept beside the code fence and for the same reason:
    ;; both hold a payload that is not Carve, and an inline rule reaching into
    ;; either paints a claim the document does not make.
    (carve--fontify-comment-blocks (0 nil))

    ;; Headings.
    ((lambda (limit) (carve--fontify-block-opener carve--heading-re limit))
     (1 'carve-markup-face)
     (3 'carve-heading-face))

    ;; List items: every marker and task box of the line, and the block that
    ;; opens behind them.  `+' is not a bullet (PART 9 §17).
    (carve--fontify-item-line ,carve--item-part-keyword)

    ;; Comment line.
    ;; A `%%' run at the start of a line, to end of line.  It paints the fence
    ;; lines of the block above too, which is why that one only has to reach
    ;; the body.
    (,(rx line-start (zero-or-more (in " \t"))
          "%%" (zero-or-more not-newline) line-end)
     (0 'font-lock-comment-face))

    ;; Block-attribute line: {#id .class key=val} on its own line.  The payload
    ;; is STRICT (PART 9 S14): each item is .class / #id / key=value / a bare
    ;; key, and an identifier never starts with a digit.  Without that, any
    ;; braced span alone on a line -- a forced `{/a/b/}`, say -- was swallowed
    ;; here as an attribute block.
    ((lambda (limit)
       (carve--fontify-block-opener carve--attribute-line-re limit))
     (1 'carve-attribute-face))

    ;; Composite figure: a BARE `::: figure' opener (PART 9 §4c,
    ;; markup-carve/carve#1215; tracked as markup-carve/carve-grammars#222).
    ;;
    ;; The kind word `figure' is RESERVED among the `:::' types: a bare opener -
    ;; the fence, its separator, the word `figure', and NOTHING else - is ONE
    ;; figure of ordered panels, a different construct from the generic
    ;; container, so it gets its own face.  This sits BEFORE the generic div rule
    ;; because `font-lock-keywords' are applied in order and a later keyword does
    ;; not override a face an earlier one already applied.
    ;;
    ;; THE TAIL OF THE LINE IS THE WHOLE DISTINCTION.  An opener carrying a
    ;; quoted title or a `[label]' (`::: figure "T"', `::: figure [g]') is not
    ;; this production at all and falls through to the rule below, which is the
    ;; generic container the clause says it stays - unchanged, metadata and all.
    ;;
    ;; THE SEPARATOR IS A SPACE RUN, never a tab (grammar.ebnf PART 7, MARKER
    ;; SEPARATORS; corpus 254 renders `:::<TAB>note' as a paragraph).  So it is
    ;; `(one-or-more " ")' and deliberately NOT the `(zero-or-more space)' the
    ;; generic rule below uses - `space' in `rx' is `[[:space:]]', which admits a
    ;; tab.  A tab-separated `:::<TAB>figure' therefore falls to that rule and
    ;; reads exactly as it did before this one existed.  Trailing whitespace
    ;; after the kind word is insignificant and may be a tab.
    ;;
    ;; RESIDUAL, written down rather than left to be rediscovered: GROUPS DO NOT
    ;; NEST - a bare `::: figure' at any depth inside an open group is a generic
    ;; container - and this rule cannot see that, because every rule in this list
    ;; is a flat per-line regexp with no container state, so a nested bare opener
    ;; over-fontifies as a group.  Same limit applies to the group caption: the
    ;; `^ ' line below the CLOSING fence is a caption only for this container
    ;; kind, and the caption rule further down claims it after any `:::' closer.
    ;; It has always done so, which is why the caption position already works
    ;; here; making it exact needs a real container model, which is
    ;; tree-sitter-carve's job rather than font-lock's.
    ((lambda (limit)
       (carve--search-outside-verse
        ,(rx line-start (zero-or-more (in " \t")) (group (>= 3 ?:))
             (one-or-more " ")
             (group "figure")
             (zero-or-more (in " \t")) line-end) limit))
     (1 'carve-figure-group-face)
     (2 'carve-figure-group-face))

    ;; Local hard-break block: `::: \', a RECOGNIZED `:::' type whose body
    ;; turns every soft break in its direct paragraph children into a hard
    ;; break (grammar PART 2, `local_hard_break_block').
    ;;
    ;; It is the one container whose kind word is punctuation, and the generic
    ;; rule below reads its kind word as a run of `[a-zA-Z0-9_|]' - so the
    ;; backslash matched the EMPTY tail of that run and came back as prose,
    ;; indistinguishable from a fence with no type at all.  The separator is a
    ;; space run and never a tab, for the reason spelled out on the figure rule
    ;; above.
    ((lambda (limit)
       (carve--search-outside-verse
        ,(rx line-start (zero-or-more (in " \t")) (group (>= 3 ?:))
             (one-or-more " ")
             (group "\\")
             (zero-or-more (in " \t")) line-end) limit))
     (1 'carve-admonition-face)
     (2 'carve-admonition-face))

    ;; Fenced block quote: `::: >', the third sigil (markup-carve/carve#1718).
    ;; It builds the same quote the `>'-prefixed form does, written without a
    ;; marker on every line, so the opener takes the QUOTE's face rather than a
    ;; container's - the sigil is the only thing on the line that says which
    ;; container this is.  It has to precede the generic rule below for the
    ;; reason the backslash does: `>' is outside that rule's kind-word class, so
    ;; the class matched empty and an admonition claimed the fence.
    ((lambda (limit)
       (carve--search-outside-verse
        ,(rx line-start (zero-or-more (in " \t")) (group (>= 3 ?:))
             (one-or-more " ")
             (group ">")
             (zero-or-more (in " \t")) line-end) limit))
     (1 'carve-blockquote-face)
     (2 'carve-blockquote-face))

    ;; Line block: `::: |', the verse container that keeps its line structure.
    ;;
    ;; Its kind word is inside the generic rule's character class, so the fence
    ;; and the pipe were already painted at column zero - but only there.  An
    ;; INDENTED `::: |' fell through to the table rule, which took the pipe for
    ;; a cell delimiter: a verse container read as a one-column table.
    ((lambda (limit)
       (carve--search-outside-verse
        ,(rx line-start (zero-or-more (in " \t")) (group (>= 3 ?:))
             (one-or-more " ")
             (group "|")
             (zero-or-more (in " \t")) line-end) limit))
     (1 'carve-admonition-face)
     (2 'carve-admonition-face))

    ;; Fenced divs and admonitions: ::: type "Title" [Label]
    ;; A name may be glued (`:::note'); a title, label or sigil needs the
    ;; spaces, so `:::[x]', `:::"T"' and `:::>' are text (C2-B-119).  Words
    ;; glued behind a name (`:::note[x]') still open it, as carve-js reads it.
    ((lambda (limit)
       (carve--search-outside-verse
        ,(rx line-start (zero-or-more (in " \t")) (group (>= 3 ?:))
             (or (seq (zero-or-more " ")
                      (group (one-or-more (in "a-zA-Z0-9_-"))))
                 (seq (zero-or-more " ") line-end)
                 " ")
             (zero-or-more not-newline) line-end)
        limit))
     (1 'carve-admonition-face)
     (2 'carve-admonition-face nil t))

    ;; The attribute run that ends a div opener (C2-B-254).
    ((lambda (limit) (carve--search-div carve--div-opener-attribute-re limit))
     (1 'carve-attribute-face))

    ;; Table.
    ;; The pipes, the header marker `|=', a cell's alignment and a lone span
    ;; marker, on a row or a continuation row only.  A `|' in prose (`a | b')
    ;; or a row with no closing pipe is text.  Alignment leads a glued brace
    ;; block (`|={>}', `|{~v .x}'); the bare 0.1 prefix (`|=>') is cell text in
    ;; 0.2 (U-056).
    (carve--fontify-table-row
     (1 'carve-table-face nil t)
     (carve--fontify-table-mark
      (progn (goto-char (match-beginning 2)) (match-end 2))
      nil
      (1 'carve-table-face)
      (2 'carve-table-face nil t)
      (3 'carve-attribute-face nil t)))

    ;; Blockquote markers and caption lines.
    ;;
    ;; The marker takes a SPACE, or stands alone on its line. Verified against
    ;; carve-rs: `>no space', `>>x', `>> x' and `>\tx' are all paragraphs -
    ;; nesting is written `> > x', a space per marker, and a tab does not
    ;; separate (markup-carve/carve#525). Without the lookahead this fontified
    ;; the marker in `>>= operator' and `>=3 items', which the language calls
    ;; prose.
    ((lambda (limit)
       (carve--fontify-block-opener
        ,(rx line-start (zero-or-more (in " \t")) (group ">")
             (or " " line-end))
        limit t))
     (1 'carve-blockquote-face))

    ;; The markers after the first: `> > x' nests.  Markers are one or more
    ;; spaces apart, never a tab.
    (,(rx line-start (zero-or-more (in " \t")) ">" " "
          (group (one-or-more (zero-or-more " ") ">" (or " " line-end))))
     (,(rx (group ">") (or " " line-end))
      (carve--start-inner-quotes)
      nil
      (1 'carve-blockquote-face)))

    ;; Blocks inside a quote, after its markers: a heading, a definition
    ;; marker and a container fence.  List markers and table rows take the
    ;; quote prefix in their own rules.
    ((lambda (limit)
       (carve--fontify-block-opener
        ,(rx line-start (zero-or-more (in " \t"))
             (one-or-more ">" " " (zero-or-more (in " \t")))
             (group (or (** 1 6 ?=) (** 1 6 ?#))) (one-or-more " ")
             (group (not (in " \t\n")) (zero-or-more not-newline)) line-end)
        limit))
     (1 'carve-markup-face)
     (2 'carve-heading-face))
    ;; A `:' line is a description only below a term; a lazy or a lone one
    ;; is paragraph text (markup-carve/carve#3493).
    ((lambda (limit)
       (carve--fontify-description
        ,(rx line-start (zero-or-more (in " \t"))
             (one-or-more ">" " " (zero-or-more (in " \t")))
             (group (or "::" ":")) (one-or-more " ") (not (in " \t\n")))
        limit))
     (1 'carve-markup-face))
    ((lambda (limit)
       (carve--search-div
        ,(rx line-start (zero-or-more (in " \t"))
             (one-or-more ">" " " (zero-or-more (in " \t")))
             (group (>= 3 ?:))
             (or (seq (zero-or-more " ") (group (one-or-more (in "a-zA-Z0-9_-"))))
                 " " line-end)
             (zero-or-more not-newline) line-end)
        limit))
     (1 'carve-admonition-face)
     (2 'carve-admonition-face nil t))

    ;; Caption: a `^ ' line below a block that takes one.
    (carve--fontify-caption
     (1 'carve-markup-face))

    ;; Definition list: :: term  /  :  definition
    ((lambda (limit)
       (carve--fontify-description
        ,(rx line-start (zero-or-more (in " \t"))
             (group (or "::" ":")) (one-or-more " ")
             (not (in " \t\n")))
        limit))
     (1 'carve-markup-face))

    ;; The block that opens behind the marker of a description or a footnote.
    (carve--fontify-body-line ,carve--item-part-keyword)

    ;; Leaf extension line: ::name[label]{attrs} alone on its line.  Not an
    ;; interrupter: under paragraph text it is text (C2-B-238, C2-B-239).
    ((lambda (limit)
       (carve--fontify-block-opener carve--leaf-extension-re limit))
     (1 'carve-markup-face)
     (2 'carve-link-text-face)
     (3 'carve-markup-face)
     (4 'carve-attribute-face))

    ;; Snippet definition: {$name}: value.  A lazy line of the text above
    ;; stays text, as the other definitions do.
    ((lambda (limit)
       (carve--fontify-definition carve--snippet-definition-re limit))
     (1 'carve-markup-face)
     (2 'carve-snippet-face)
     (3 'carve-markup-face))

    ;; Footnote definition: [^id]:
    ((lambda (limit)
       (carve--fontify-definition
        ,(rx line-start (group "[^" (one-or-more (not (in "]\n"))) "]:")
             (one-or-more " ") (not (in " \t\n")))
        limit))
     (1 'carve-footnote-face))

    ;; Reference definition: [label]: url
    ;;
    ;; Named for the definition and nothing else.  It used to read "Reference /
    ;; link definition", and a rule that matches only a definition line was the
    ;; nearest thing in this file to the words "reference link" - so the
    ;; construct ledger cited it as the evidence that this mode highlights a
    ;; reference LINK, one construct over (markup-carve/emacs-carve#19).
    ;; An indented one is text.
    ((lambda (limit)
       (carve--fontify-definition
        ,(rx-to-string
          `(seq line-start
                (group "[" (not (in "^]\n")) (zero-or-more (not (in "]\n"))) "]" ":")
                (opt (one-or-more " ") (group (one-or-more (not (in " \t\n"))))
                     (opt " " (group (or ,(carve--quoted-rx "\"") ,(carve--quoted-rx "'"))))
                     (opt " " (group ,carve--attribute-block-rx))
                     (zero-or-more (in " \t")) line-end)))
        limit))
     (1 'carve-footnote-face)
     (2 'carve-url-face nil t)
     (3 'carve-link-text-face nil t)
     (4 'carve-attribute-face nil t))

    ;; Abbreviation definition: *[TERM]: expansion
    ;;
    ;; An invisible block, like the two definitions above: it renders nothing
    ;; where it sits and supplies the title for every later occurrence of the
    ;; term.  The term is a SINGLE alphanumeric word (grammar PART 5) - a
    ;; bracketed term holding a space or a dot is not a definition and the line
    ;; stays prose, so the character class is what does the rejecting.
    ((lambda (limit)
       (carve--fontify-definition
        ,(rx line-start
             (group "*[" (one-or-more (in "a-zA-Z0-9")) "]" ":")
             (one-or-more " ") (not (in " \t\n")))
        limit))
     (1 'carve-markup-face))

    ;; Footnote reference.
    ;; [^id], a reference to a footnote defined elsewhere.
    (carve--fontify-footnote-reference
     (1 'carve-footnote-face))

    ;; Inline footnote.
    ;; `^[content]' carries its own text (markup-carve/carve#404) and had no
    ;; rule: the row read as implemented on the strength of the REFERENCE rule
    ;; above, one construct over, and the run itself came back as prose.
    (,(rx (group "^[") (group (zero-or-more (not (in "]\n")))) (group "]"))
     (1 'carve-footnote-face)
     (2 'carve-link-text-face)
     (3 'carve-footnote-face))

    ;; A comment inside a label.  A `%%' at the start of a link, image or
    ;; container label, or after a space inside one, hides the rest of the
    ;; LABEL (markup-carve/carve#2562): `[a %% b](u)' is a link with the text
    ;; `a', and `::: note [%% hidden]' has an empty label.  The `%' itself is
    ;; inert in the syntax pass, so the closing bracket and the tail stay live.
    (carve--fontify-label-comment
     (1 'font-lock-comment-face))

    ;; The title and the label of a div opener.  After the label comment above,
    ;; which keeps its face.
    ((lambda (limit) (carve--fontify-div-tail limit))
     (1 'carve-link-text-face keep t)
     (2 'carve-link-text-face keep t))

    ;; Reference image and collapsed reference image.
    ;; ![alt][ref] and ![alt][].
    ;;
    ;; An image has the same three spellings a link has, and only the inline
    ;; one had a rule - so `![alt][ref]' was claimed by the reference LINK rule
    ;; below, which starts one character to the right: the `!' was left as
    ;; prose and the whole thing read as a link to a reference.  The label is
    ;; starred, so the collapsed form is the same match with nothing between
    ;; the second pair of brackets.
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\") (group "!" "[") (group (** 0 500 (or (not (in "]\n")) (seq "\n" (zero-or-more (in " \t")) (not (in " \t\n]")))))) (group "]")
          (group "[") (group (** 0 500 (not (in "]\n")))) (group "]"))
     (1 'carve-markup-face)
     (2 'carve-link-text-face)
     (3 'carve-markup-face)
     (4 'carve-markup-face)
     (5 'carve-url-face)
     (6 'carve-markup-face))

    ;; Images: ![alt](src)
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\") (group "!" "[") (group (** 0 500 (or (not (in "]\n")) (seq "\n" (zero-or-more (in " \t")) (not (in " \t\n]")))))) (group "]")
          (group "(") (group (** 0 500 (not (in ")\n")))) (group ")"))
     (1 'carve-markup-face)
     (2 'carve-link-text-face)
     (3 'carve-markup-face)
     (4 'carve-markup-face)
     (5 'carve-url-face)
     (6 'carve-markup-face))

    ;; Cross-reference: </#id>
    (carve--fontify-cross-reference
     (0 'carve-url-face))

    ;; Inline link.
    ;; [text](url), and the titled form.
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\") (group "[") (group (** 0 500 (or (not (in "]\n")) (seq "\n" (zero-or-more (in " \t")) (not (in " \t\n]")))))) (group "]")
          (group "(") (group (** 0 500 (not (in ")\n")))) (group ")"))
     (1 'carve-markup-face)
     (2 'carve-link-text-face keep)
     (3 'carve-markup-face)
     (4 'carve-markup-face)
     (5 'carve-url-face)
     (6 'carve-markup-face))
    ;; Reference link and collapsed reference link.
    ;; [text][ref] and [text][].
    ;;
    ;; One rule for both: the second label is starred, so an empty one matches
    ;; as readily as a named one.  Written down because the collapsed spelling
    ;; is a construct of its own in the grammar, and a rule nobody names reads
    ;; as a construct nobody implemented.
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\") (group "[") (group (** 0 500 (or (not (in "]\n")) (seq "\n" (zero-or-more (in " \t")) (not (in " \t\n]")))))) (group "]")
          (group "[") (group (** 0 500 (not (in "]\n")))) (group "]"))
     (1 'carve-markup-face)
     (2 'carve-link-text-face keep)
     (3 'carve-markup-face)
     (4 'carve-markup-face)
     (5 'carve-url-face)
     (6 'carve-markup-face))

    ;; Display math: $$`...`
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\")
          (group "$$`" (minimal-match (zero-or-more not-newline)) "`"))
     (1 'carve-math-face))
    ;; Inline math: $`...`
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\")
          (group "$`" (minimal-match (zero-or-more not-newline)) "`"))
     (1 'carve-math-face))

    ;; Inline literal: !`...`  (a `!' prefix on a verbatim span; renders as
    ;; literal prose, not code -- mirrors the `$'-math prefix above).  Kept
    ;; before the inline code span so the `!'+backtick run is claimed as one
    ;; unit and the `!' is not left as stray prose.
    (,(rx (group "!`" (minimal-match (zero-or-more not-newline)) "`"))
     (1 'carve-code-face))

    ;; Raw inline code: `code`{=html}
    (,(rx (group "`" (minimal-match (one-or-more not-newline)) "`")
          (group "{=" (one-or-more (in "a-zA-Z")) "}"))
     (1 'carve-code-face)
     (2 'carve-attribute-face))

    ;; Code span.
    ;; The inline `code` run.  A matcher rather than a regexp because the
    ;; pairing is a run of N backticks against a run of exactly N, which an
    ;; Emacs regexp cannot say (markup-carve/emacs-carve#21).
    (carve--fontify-code-span
     (1 'carve-code-face keep))

    ;; Autolinks: <https://...>, any other scheme, and <email>.
    ;; After the verbatim rules: `<x:y>' in a code span is code.
    (carve--fontify-autolink
     (1 'carve-url-face))

    ;; The reserved include directive `{{ path #section @key:value }}' (PART 9
    ;; section 19).  The core leaves it literal and a processor expands it only
    ;; when a host supplies a resolver - but a mode that does not know the shape
    ;; does not leave it alone: the directive's own selector is spelled with
    ;; constructs this file already matches, so `#section' took the tag face and
    ;; an option slot took the mention face.
    ;;
    ;; ORDER IS THE WHOLE MECHANISM here.  It sits AFTER the code-span keywords,
    ;; so a directive inside `code' keeps the code face (font-lock does not
    ;; override a face already set), and BEFORE the mention and tag keywords, so
    ;; they find the run already claimed.
    (carve--fontify-include
     (1 'carve-markup-face)
     (3 'carve-include-face)
     (5 'carve-markup-face)
     ;; The TAIL gets anchored matchers rather than more groups, because a
     ;; directive carries any number of option slots and a group spells a fixed
     ;; count.
     ;;
     ;; THE PRE-FORM REWINDS. font-lock leaves point at the end of the whole
     ;; match, which is past the tail, so an anchored search from there finds
     ;; nothing and the tag keyword downstream claimed `#section` again. It
     ;; moves point back to the tail and returns the tail's end as the limit -
     ;; not the end of the LINE, or a `#word' after the closing braces would be
     ;; read as a selector.
     ("\\(#[A-Za-z_][A-Za-z0-9_-]*\\)"
      (progn (goto-char (match-beginning 4)) (match-end 4))
      nil
      (1 'carve-include-section-face))
     ;; THE VALUE IS AN `attribute_value', so it may be quoted and a quoted one
     ;; carries spaces.  Read as a run of non-space characters it scoped `"two'
     ;; and left `words"' out of the option (markup-carve/emacs-carve#35,
     ;; upstream carve-grammars#411).  Both quoted alternatives require their
     ;; closing quote, so an UNTERMINATED one falls back to the unquoted
     ;; reading and still stops at the space rather than pairing with a quote
     ;; further along, and both exclude the newline as `quoted_value' does
     ;; [CARVE-P4-006].  Spelled with `rx' because the path alternative in the
     ;; keyword above is the same shape and the two have to stay readable
     ;; against each other.
     (,(rx (group "@" (in "A-Za-z_") (zero-or-more (in "A-Za-z0-9_-")))
           (opt (group ":")
           (group (or (seq ?\" (zero-or-more (or (seq ?\\ not-newline)
                                                 (not (in ?\" ?\\ ?\n)))) ?\")
                      (seq ?' (zero-or-more (or (seq ?\\ not-newline)
                                                (not (in ?' ?\\ ?\n)))) ?')
                      (one-or-more (not (in " \t}" ?\n)))))))
      (progn (goto-char (match-beginning 4)) (match-end 4))
      nil
      (1 'carve-include-option-face)
      (2 'carve-markup-face nil t)
      (3 'carve-include-value-face nil t)))

    ;; A snippet use `{{ $name }}' (C2-I-128, C2-B-237).  After the include
    ;; keyword, which skips this shape, so a use spelled inside a quoted path
    ;; keeps the path's face.
    (,(rx (or line-start (not (in "\\"))) (zero-or-more "\\\\")
          (regexp carve--snippet-use-re))
     (1 'carve-markup-face)
     (2 'carve-snippet-face)
     (3 'carve-markup-face))

    ;; Escaped char: a backslash before an ASCII punctuation character.
    ;;
    ;; The pair is markup: the backslash is consumed and the character is
    ;; literal, so `\\*not bold\\*' is four words and no emphasis.  Claiming the
    ;; pair is also what ENFORCES that - font-lock does not override a face an
    ;; earlier keyword set, and a delimiter that already carries this face can
    ;; no longer open a run for the emphasis rules further down.
    ;;
    ;; It sits after the verbatim rules on purpose: inside a code span a
    ;; backslash is content, and those rules have already claimed it.
    (,(rx (group "\\" (in "!-/:-@[-`{-~")))
     (1 'carve-markup-face))

    ;; Hard break: a backslash at the end of a line.
    ;;
    ;; The one inline mark that leaves nothing behind when rendered, which is
    ;; exactly why it wants a face: an accidental trailing backslash and a
    ;; deliberate line break looked identical.  A newline is not punctuation,
    ;; so the escape rule above cannot reach it.
    (,(rx (group "\\") line-end)
     (1 'carve-markup-face))

    ;; Braced comment.
    ;; The delimited comment `{% ... %}' (PART 9 S21a,
    ;; markup-carve/carve#1239).  It hides its payload the way `%%' hides the
    ;; rest of a line, so the whole run takes the comment face and the emphasis
    ;; rules below never reach inside: `{% *not bold* %}' must not colour a bold
    ;; run.  It sits AFTER the inline code span rule on purpose -- font-lock
    ;; applies keywords in order and does not override a face already set, so a
    ;; `{%' inside `` ` `` stays code -- and BEFORE the emphasis rules, so the
    ;; payload is claimed before they see it.
    (carve--fontify-braced-comment
     (0 'font-lock-comment-face))

    ;; Addition: {+ins+}
    ;;
    ;; The four editorial constructs were one rule under one name, so four rows
    ;; of the construct ledger read as unimplemented while the colour was
    ;; already there (markup-carve/emacs-carve#19).  Splitting them is what
    ;; lets each say what it is; the face stays shared, because the reader's
    ;; question is whether a run is editorial markup at all.
    ;;
    ;; EVERY ONE REQUIRES CONTENT.  An empty brace pair is TEXT, not an empty
    ;; edit (markup-carve/carve#1447): `{++}' and `{##}' render literally, and
    ;; the combined rule painted both as markup because its content was a
    ;; `zero-or-more'.
    (,(rx (group "{+" (minimal-match (one-or-more not-newline)) "+}"))
     (1 'carve-critic-face))

    ;; Deletion: {-del-}
    (,(rx (group "{-" (minimal-match (one-or-more not-newline)) "-}"))
     (1 'carve-critic-face))

    ;; Editorial comment: {# comment #}
    ;; A matcher for the same reason as the delimited comment above: the run
    ;; is bounded by its paragraph, not by its line.
    (carve--fontify-editorial-comment
     (1 'carve-critic-face))

    ;; The BRACED (forced) spellings: `{*x*}' emphasizes intraword, where the
    ;; bare `*x*' obeys the word-boundary rules (PART 9 S22).  Every mark has
    ;; one, and superscript and subscript have ONLY this form - a bare `^' or
    ;; `,' is literal text.
    ;;
    ;; SEVEN RULES RATHER THAN ONE, and the reason is what they paint.  A
    ;; single rule keyed on a back-reference cannot tell which delimiter it
    ;; matched, so all seven took `carve-markup-face': a forced bold read the
    ;; same as a forced strikethrough, and neither read like the bare spelling
    ;; it means.  Split, each one carries the face of the mark it is - and each
    ;; is named, which is what the construct ledger could not see before
    ;; (markup-carve/emacs-carve#19).
    ;;
    ;; The content is `one-or-more', so an empty pair stays text: `{^^}' and
    ;; `{**}' are prose, the same ruling the editorial rules above follow.

    ;; Forced strong: {*...*}
    (,(rx (group "{*" (minimal-match (one-or-more not-newline)) "*}"))
     (1 'carve-bold-face))

    ;; Forced emphasis: {/.../}
    (,(rx (group "{/" (minimal-match (one-or-more not-newline)) "/}"))
     (1 'carve-italic-face))

    ;; Forced underline: {_..._}
    (,(rx (group "{_" (minimal-match (one-or-more not-newline)) "_}"))
     (1 'carve-underline-face keep))

    ;; Forced strike: {~...~}
    (,(rx (group "{~" (minimal-match (one-or-more not-newline)) "~}"))
     (1 'carve-strike-face keep))

    ;; Forced highlight: {=...=}
    (,(rx (group "{=" (minimal-match (one-or-more not-newline)) "=}"))
     (1 'carve-highlight-face keep))

    ;; Superscript: {^...^}
    (,(rx (group "{^" (minimal-match (one-or-more not-newline)) "^}"))
     (1 'carve-markup-face))

    ;; Subscript: {,...,}
    (,(rx (group "{," (minimal-match (one-or-more not-newline)) ",}"))
     (1 'carve-markup-face))

    ;; Inline span.
    ;; `[text]{.c}' - a bracketed run whose only job is to carry the attribute
    ;; block that follows it.  The block itself is the rule below; the brackets
    ;; had nothing, so the row cited the CODE span rule.  The `{' is what
    ;; distinguishes the span from a link, so it is required and not consumed.
    (,(rx (group "[") (group (zero-or-more (not (in "][\n")))) (group "]")
          "{")
     (1 'carve-markup-face)
     (2 'carve-link-text-face)
     (3 'carve-markup-face))

    ;; Inline attribute block attached to a node: {.class #id key=val}
    ;;
    ;; The language branch is spelled out rather than folded into the leading
    ;; `.#' class, because Emacs regexps have no lookahead and the tag has a
    ;; LENGTH limit: a subtag is at most eight characters, so `{:toolongtag}'
    ;; is prose.  Letting the trailing `}' do the anchoring is what rejects it -
    ;; the tag can only be followed by the closing brace or by a further item.
    ;;
    ;; The payload excludes the newline in both branches.  An INLINE block may
    ;; not cross a line (markup-carve/carve#897 - only the standalone attribute
    ;; LINE continues), and without that exclusion an unclosed block ran on
    ;; through the prose below it to the next `}' anywhere in the buffer.
    ;;
    ;; The FIRST character after the `.' or `#' is a strict identifier start,
    ;; the way it is on the attribute LINE above.  Without it `{##}' read as an
    ;; id of `#': an EMPTY BRACE PAIR IS TEXT (markup-carve/carve#1447), and
    ;; this rule was the last one still claiming one.
    (carve--fontify-inline-attribute
     (1 'carve-attribute-face))

    ;; Bold italic: the combined `/*...*/' opener.
    ;;
    ;; One construct, not a bold nested in an italic: the boundary guards apply
    ;; to the outer `/' and the inner `*' is part of a two-character token.  It
    ;; has to precede the bare italic rule below, which matched `/*both*/' as a
    ;; plain italic - a run painted as one mark when the renderer gives it two.
    (carve--fontify-bold-italic-run
     (1 'carve-bold-italic-face keep))

    ;; Bare emphasis delimiters (word-boundary approximation).
    (carve--fontify-bold-run
     (1 'carve-bold-face keep))
    (carve--fontify-italic-run
     (1 'carve-italic-face keep))
    ;; Bare `_x_', `~x~' and `=x=' are text in 0.2 (U-065 to U-067); only
    ;; the braced spellings below mark underline, strike and highlight.

    ;; Citation groups: [+@key, loc; @key2] — highlight @key and the +/- markers.
    ;; A citation bracket has no (url)/[ref]/{attr} tail.
    (,(rx (group "[" (opt "+"))
          (** 0 500 (not (in "@]\n")))
          (group "@" (one-or-more (in "A-Za-z0-9_:.#$%&+?<>~/-")))
          (** 0 500 (not (in "]\n")))
          "]"
          (not (in "([{" ?\n)))
     (1 'carve-mention-face)
     (2 'carve-mention-face))
    ;; Also match citation brackets at end-of-line.
    (,(rx (group "[" (opt "+"))
          (** 0 500 (not (in "@]\n")))
          (group "@" (one-or-more (in "A-Za-z0-9_:.#$%&+?<>~/-")))
          (** 0 500 (not (in "]\n")))
          "]" eol)
     (1 'carve-mention-face)
     (2 'carve-mention-face))

    ;; CodeCallout markers: <N> with digits only.
    (,(rx (group "<" (one-or-more digit) ">"))
     (1 'carve-markup-face))

    ;; Mentions and tags (word boundary).  A dot is interior only: in
    ;; `ping @markus.' the dot is sentence punctuation (`dotted_name').  The
    ;; name holds an ASCII letter, so `#123' and `@5' are text (carve#4809).
    ((lambda (limit) (carve--fontify-name "@" limit))
     (1 'carve-mention-face))
    ((lambda (limit) (carve--fontify-name "#" limit))
     (1 'carve-tag-face))

    ;; Extension inline: :name[content]
    ;;
    ;; The name must start with a letter or `_' (grammar PART 3), so `:1[x]' is
    ;; literal text - which is what the character classes here say.  Distinct
    ;; from the `:name:' symbol below by its closing bracket, and from a
    ;; definition-list line by having no space after the colon.
    ;; The name does not end in `_' or `-' and no extension opens right
    ;; behind a colon: `:a-[x]' and `std::vec[0]' are text (C2-I-094, C2-I-129).
    ((lambda (limit)
       (carve--fontify-inline-extension
        ,(rx (group ":" (regexp carve--extension-name-re))
             (group "[") (group (zero-or-more (not (in "]\n")))) (group "]"))
        limit))
     (1 'carve-markup-face)
     (2 'carve-markup-face)
     (3 'carve-link-text-face)
     (4 'carve-markup-face))

    ;; Symbol shortcodes :name: (word boundary; first name char is a letter,
    ;; digit, `+` or `-`, so `:+1:` / `:-1:` match but `:_x:` stays literal).
    (,(rx (or bol space (in "([")) (group ":" (in "a-zA-Z0-9+-") (zero-or-more (in "a-zA-Z0-9_+-")) ":"))
     (1 'carve-symbol-face))

    ;; Thematic break.  Leading whitespace is allowed: a break can open inside
    ;; a container, where the content column is not zero, and Carve has no
    ;; indented code block to disambiguate against.
    ((lambda (limit)
       (carve--search-div
        ,(rx line-start (zero-or-more (in " \t"))
             (zero-or-more ">" " " (zero-or-more (in " \t")))
             (group (>= 3 ?*)) (zero-or-more (in " \t")) line-end)
        limit 0))
     (1 'carve-markup-face))

    ;; Any other attribute block, `{key=val}' or `{key}'.  It comes this late
    ;; because braces are common in text: only the face of the element in front
    ;; tells the block apart from `/users/{id}'.
    (carve--fontify-element-attributes
     (0 'carve-attribute-face t))

    ;; THE TYPOGRAPHIC REPLACEMENTS (PART 9 S8).  Every rule below matches a run the
    ;; renderer REPLACES with a character the author did not type, so the face
    ;; is on the source spelling rather than on any markup: it is the only way
    ;; the buffer can show that `-->' will not survive as three characters.
    ;;
    ;; They come LAST in this list, after every verbatim and every block rule,
    ;; because font-lock does not override a face an earlier keyword set - so a
    ;; `--' inside a code span, a comment, a URL or a thematic break is already
    ;; claimed and stays claimed.  Longest-first within the family, so `<-->'
    ;; is one arrow rather than an arrow and a dash.

    ;; Braced en dash `{--}'.
    ;; It is an EN DASH, not an empty deletion (markup-carve/carve#1447).
    ;; It exists for the position the flag guard leaves unspellable - a dash
    ;; with whitespace before it and a word after it.  It leads the family
    ;; because it is the longest token in it: the hyphen-run rule below sees a
    ;; `--' left-flanked by the opening brace and would convert that, leaving the
    ;; braces as prose.
    (,(rx (group "{--}"))
     (1 'carve-typographic-face))

    ;; C2-I-115 and C2-I-117 classify the whole sign run first.
    (carve--fontify-operator-run
     (1 'carve-typographic-face))

    ;; Em dash, en dash.
    ;; A hyphen run, minus the flag shapes.
    (carve--fontify-hyphen-run
     (1 'carve-typographic-face))

    ;; Ellipsis: ...
    (,(rx (group "..."))
     (1 'carve-typographic-face))

    ;; Typographic symbols: (tm) +-.  `(c)' and `(r)' are text (carve#4808).
    (,(rx (group (or "(tm)" "+-")))
     (1 'carve-typographic-face))

    ;; An attribute block with no element in front.  Last, because it takes the
    ;; faces of the rules above back off.
    (carve--fontify-literal-attributes
     (0 (get-text-property (match-beginning 0) 'face) t)))
  "Font-lock keywords for `carve-mode'.")

;;;; Constructs this mode does not fontify, and why
;; The rest of the language has a rule above.  These do not, and each line says
;; what the obstacle is rather than that there is one - a construct with no
;; rule and no reason is indistinguishable from one nobody looked at
;; (markup-carve/emacs-carve#19).
;; `paragraph'     - the fallback block.  It has no marker and no delimiter,
;;                   and its content is the default face by definition, so
;;                   there is nothing for a rule to match or to paint.
;; `blank_line'    - carries no marker of its own.
;; `soft_break'    - a newline inside a paragraph; same reason.
;; `smart_quote'   - the construct is EVERY `"' and `'' in prose.  A rule for
;;                   it would put a face on the apostrophe of every
;;                   contraction, and it cannot separate the quote an author
;;                   means from the one inside a word: the information a face
;;                   would add is already in the character.  This is the one
;;                   entry here that is a judgement rather than an obstacle -
;;                   the whole rest of the typographic family IS painted above,
;;                   and adding this one is one regexp.  RULED, not pending:
;;                   markup-carve/emacs-carve#23 settled it as a deliberate
;;                   non-rule, which is why the ledger row is UNSUPPORTED with
;;                   this reason rather than a GAP waiting on someone.  One
;;                   regexp and a row edit overturn it if the call changes.
;; NOT ON THIS LIST, because they are over-approximations rather than gaps:
;; every block opener here allows a leading indent, and a per-line rule cannot
;; tell a container's content column from a stray indent at the top level,
;; where the language says an indented opener is literal text.  See the
;; README's "Known limitations".
;; ONE UNBROKEN COMMENT BLOCK, deliberately.  The construct ledger reads the
;; FIRST line after every gap in a comment run as a rule name, so a blank `;;'
;; line here would put these sentences into this surface's rule vocabulary and
;; seed the very rows they deny - `paragraph' read as implemented, citing the
;; line that says it is not.

(defun carve--fontify-metadata (limit)
  "Fontify the next metadata block between point and LIMIT."
  (let (found)
    (while (and (not found)
                (re-search-forward (rx line-start "---") limit t))
      (let* ((beg (line-beginning-position))
             (end (save-excursion (goto-char beg) (carve--metadata-end))))
        (when end
          (goto-char (min end limit))
          (set-match-data (list beg (point)))
          (setq found t))))
    found))

;;;; Syntax propertizing

;; WHY THIS PASS EXISTS.
;;
;; `%' carries the comment-start flags in the syntax table below, so `%%'
;; opens a comment to end of line ANYWHERE in the buffer, with no regard for
;; what it sits inside.  Syntactic fontification runs BEFORE the font-lock
;; keywords and the keywords are non-override, so the comment face wins a
;; region no later rule can take back: a `%%' in a code span, in a link label
;; or in a fenced body claimed the rest of its line and the span, the link or
;; the block stopped being one (markup-carve/emacs-carve#22).  No ordering of
;; the keywords reaches that, because the face is already there when they run.
;; Only the syntax properties do, which is what this pass writes.
;;
;; WHAT IT WRITES.  Punctuation syntax on a `%' that cannot open a comment
;; where it stands.  A two-character comment opener whose first character is
;; punctuation opens nothing, so clearing the flags on the `%' is the whole
;; mechanism - no other character's syntax is touched, and the comment
;; constructs that ARE comments keep working unchanged.
;;
;; ONE PASS OVER THE WHOLE BUFFER, and that is a deliberate cost.  The state
;; this needs is block state: whether a line sits inside a fence is a fact
;; about every line above it, and there is no cheaper honest place to start
;; than the top.  `carve--syntax-propertize-extend-region' therefore widens
;; every request to the whole buffer, which also means the buffer is scanned
;; ONCE per change rather than once per font-lock chunk.

(defun carve--inert-percent (beg end)
  "Clear the comment-opening syntax flags on every `%\\=' between BEG and END."
  (save-excursion
    (goto-char beg)
    (while (search-forward "%" end t)
      (put-text-property (1- (point)) (point)
                         'syntax-table (string-to-syntax ".")))))

(defun carve--closing-backtick-run (from limit len)
  "Return the start of the first run of exactly LEN backticks in [FROM, LIMIT).
Return nil when there is none.  EXACTLY LEN, because a run of a different
length does not close this one: `a ``x `y` z`` w\\=' is one span whose payload
holds a literal backtick pair."
  (save-excursion
    (goto-char from)
    (catch 'found
      (while (search-forward "`" limit t)
        (let ((run-beg (1- (point))))
          (skip-chars-forward "`" limit)
          (when (= (- (point) run-beg) len)
            (throw 'found run-beg))))
      nil)))

(defun carve--propertize-backtick-run (limit)
  "Point is on the first backtick of a run; protect its payload and step over it.
A backtick run is verbatim - a code span, an inline literal, a math run or a
raw inline - and the spec says so in as many words: code spans protect their
content, and `%%\\=' inside one is literal.  An UNPARTNERED run is text, so what
follows it stays live.  LIMIT is the end of the paragraph; in verse a run
closes on its own line."
  (let* ((beg (point))
         (open-end (progn (skip-chars-forward "`" limit) (point)))
         (len (- open-end beg))
         (verse (save-match-data (carve--owning-line-block beg)))
         (stop (if verse (min limit (line-end-position)) limit))
         (close (carve--closing-backtick-run open-end stop len)))
    (when close
      (carve--inert-percent open-end close)
      (goto-char (min limit (+ close len))))))

(defun carve--propertize-autolink (limit)
  "Protect the autolink's payload at the `<\\=' at point, up to LIMIT.
An autolink's text IS its destination, so nothing in it is markup: the `%%\\='
of a percent-encoded path is part of the URL."
  (if (and (looking-at (rx "<" (or "http" "mailto:"
                                   (seq (one-or-more (in "a-zA-Z0-9._%+-")) "@"))
                           (zero-or-more (not (in "> "))) ">"))
           (<= (match-end 0) limit))
      (progn (carve--inert-percent (point) (match-end 0))
             (goto-char (match-end 0)))
    (forward-char 1)))

(defun carve--propertize-label (limit)
  "Protect the link, image or span at the `[\\=' at point, up to LIMIT.
A bracket run that CLOSES and carries a payload which ALSO closes -
`](dest)\\=', `][ref]\\=' or `]{attrs}\\=' - is a link, an image or a span, and
the line goes on after it: the engine renders `a [x %% y](u) z\\=' as a link
followed by `z\\='.  Anything less is not one, and there the comment really does
reach the end of the line: `a [x %% y] z\\=' and `a [x %% y](u z\\=' both render
`a [x\\='.  So the payload\\='s own closer is required, not just its opener."
  (let* ((close (save-excursion
                  (goto-char (1+ (point)))
                  (catch 'found
                    (while (search-forward "]" limit t)
                      (unless (eq (char-before (1- (point))) ?\\)
                        (throw 'found (1- (point)))))
                    nil)))
         (opener (and close (char-after (1+ close))))
         (closer (cdr (assq opener '((?\( . ")") (?\[ . "]") (?{ . "}")))))
         (payload-end (and closer
                           (save-excursion
                             (goto-char (+ 2 close))
                             (search-forward closer limit t)))))
    (if (not payload-end)
        (forward-char 1)
      ;; The payload is verbatim too: `[x](u%%v)' links to `u%%v'.
      (carve--inert-percent (1+ (point)) payload-end)
      (goto-char payload-end))))

(defun carve--propertize-braced-comment (limit)
  "Protect the `{%\\=' or `{#\\=' run at point, up to LIMIT, and step over it.
Both hold a payload the reader is not meant to read as markup, so a `%%\\='
inside one must not open a comment that outlives the closer:
`a {% x %% y %} z\\=' renders `a  z\\=', with the `%}\\=' still closing and the
`z\\=' still prose."
  (let* ((closer (if (eq (char-after (1+ (point))) ?%) "%}" "#}"))
         (close (save-excursion
                  (goto-char (+ 2 (point)))
                  (search-forward closer limit t))))
    (if close
        (progn (carve--inert-percent (point) close)
               (goto-char close))
      (forward-char 1))))

(defun carve--propertize-percent (limit)
  "Decide whether the `%\\=' run at point, before LIMIT, opens a comment.
A `%%\\=' run is a comment marker only when it is PRECEDED BY WHITESPACE or
begins its line (spec, \"Comments\"): `The value is 50%% increase\\=' stays
literal, which is what keeps a percentage safe.  A run that opens a comment
takes the rest of its line and there is nothing inside it left to protect."
  (let* ((beg (point))
         (run-end (progn (skip-chars-forward "%" limit) (point)))
         (before (if (> beg (point-min)) (char-before beg) ?\n)))
    ;; A TAB separates only as indentation: `b<TAB>%% x' is text in the
    ;; engine, and a tab-indented `%%' line is a comment.
    (if (and (>= (- run-end beg) 2)
             (or (memq before '(?\s ?\n))
                 (and (eq before ?\t)
                      (save-excursion (goto-char beg)
                                      (skip-chars-backward " \t")
                                      (bolp)))))
        (end-of-line)
      (carve--inert-percent beg run-end)
      (goto-char run-end))))

(defun carve--propertize-prose (beg end)
  "Protect every verbatim run between BEG and END.
BEG to END is one paragraph's worth of prose: an inline run may cross a soft
line break but not a blank line, so a paragraph is the widest a `\\=`\\=' run
can reach."
  (goto-char beg)
  (while (< (point) end)
    (let ((char (char-after)))
      (cond
       ;; A backslash makes the next character literal, so `\\%%' opens
       ;; nothing.  Worded without the construct's own name on the first line:
       ;; the construct ledger reads that line as a rule name, and this one
       ;; took the citation away from the font-lock rule that paints the pair.
       ((eq char ?\\)
        (when (eq (char-after (1+ (point))) ?%)
          (carve--inert-percent (1+ (point)) (min end (+ 2 (point)))))
        (goto-char (min end (+ 2 (point)))))
       ((eq char ?`) (carve--propertize-backtick-run end))
       ((eq char ?<) (carve--propertize-autolink end))
       ((eq char ?\[) (carve--propertize-label end))
       ((and (eq char ?{) (memq (char-after (1+ (point))) '(?% ?#)))
        (carve--propertize-braced-comment end))
       ((eq char ?{)
        (let ((close (carve--attribute-run-end (point) end)))
          (when close (carve--inert-percent (point) close))
          (goto-char (or close (1+ (point))))))
       ((eq char ?%) (carve--propertize-percent end))
       (t (forward-char 1))))))

(defun carve--continued-quote-p ()
  "Whether unmarked prose above continues a quote that already opened."
  (save-excursion
    (beginning-of-line)
    (while (and (zerop (forward-line -1))
                (zerop (carve--quote-depth))
                (memq (carve--line-kind) '(text indented))))
    (and (> (carve--quote-depth) 0)
         (not (carve--paragraph-state t))
         (looking-at carve--quote-prefix-re)
         (progn (goto-char (match-end 0))
                (memq (carve--line-kind) '(text marker))))))

(defun carve--extend-quote-host (host pad)
  "Extend HOST with the next quote after PAD columns of indentation."
  (let ((item (and (> pad 0)
                   (carve--matching-body pad
                             (carve--replay-bodies (carve--prior-host-state host))))))
    (append host (if item (list item 'quote) '(quote)))))

(defun carve--owning-line-block (pos)
  "Return the width of the line block enclosing POS, if present."
  (carve--ask-hosts pos #'carve--line-block-width))

(defun carve--ask-hosts (pos ask)
  "Return the first non-nil value of ASK for the containers around POS.
ASK takes the replay state of a quote level and the indentation behind it."
  (save-excursion
    (goto-char pos)
    (beginning-of-line)
    (let ((tab-width 4) host (base 0) width)
      (while (progn
               (skip-chars-forward " \t")
               (setq width (funcall ask (carve--prior-host-state host)
                                    (- (carve--source-column) base)))
               (and (not width) (looking-at "> ")))
        (setq host (carve--extend-quote-host host (- (carve--source-column) base)))
        (forward-char 2)
        (setq base (carve--source-column)))
      width)))

(defun carve--ordered-interruption-p (state pad)
  "Check whether an ordered marker at PAD can interrupt a paragraph in STATE."
  (or (not (and (or (memq (carve--replay-paragraph state) '(item definition footnote quote))
                    (and (carve--replay-bodies state)
                         (eq (carve--replay-paragraph state) 'label)
                         (> pad (carve--replay-label state)))) (>= pad (or (carve--body-column-at state) 0))))
      (not (looking-at (rx (+ (in "a-zA-Z0-9")) (in ".)"))))
      (looking-at (rx (or (seq (* "0") "1") (in "aAiI")) (in ".)")))))

(defun carve--item-prefix-active-p (&optional first)
  "Reject lazy item markers and initials before a candidate fence.
With FIRST non-nil only the first item marker of the line counts."
  (save-excursion
    (beginning-of-line)
    (catch 'invalid
      (let (item host (base 0) (tab-width 4))
        (while (progn (skip-chars-forward " \t")
                      (looking-at (rx (or "> " (regexp carve--fence-item-re)))))
          (let ((end (match-end 0)))
            (let ((state (carve--prior-host-state host))
                  (pad (- (carve--source-column) base)))
              (when (and (not item)
                         (or (carve--line-block-width state pad)
                             (and (eq (carve--replay-paragraph state) 'label) (> pad (carve--replay-label state))
                                  (not (and (carve--replay-bodies state) (looking-at carve--fence-item-re))))))
                (throw 'invalid nil)))
            (if (eq (char-after) ?>)
                (progn (setq host (carve--extend-quote-host host (- (carve--source-column) base)))
                       (setq base (save-excursion (goto-char end) (carve--source-column))))
              (when (or (not (carve--valid-body-prefix-p))
                        (and (not item)
                             (or (carve--lazy-body-marker-p (carve--prior-host-state host)
                                                            (- (carve--source-column) base))
                                 (not (carve--ordered-interruption-p
                                       (carve--prior-host-state host)
                                       (- (carve--source-column) base))))))
                (throw 'invalid nil))
              (when first (throw 'invalid t))
              (setq item t))
            (goto-char end)))
        (when (and (looking-at "```") (carve--owning-line-block (point)))
          (throw 'invalid nil)))
      t)))

(defun carve--item-quote-continuation-p ()
  "Return non-nil for a continuing quote opened on an item marker line."
  (save-excursion
    (beginning-of-line)
    (skip-chars-forward " \t")
    (let ((pad (carve--source-column)) (depth (carve--quote-depth)))
      (when (> pad 0)
        (while (and (zerop (forward-line -1))
                    (>= (carve--quote-depth) depth)
                    (not (bobp))))
        (skip-chars-forward " \t")
        (when (and (< (carve--source-column) pad)
                   (not (carve--in-paragraph-p))
                   (looking-at carve--fence-item-re))
          (while (and (looking-at carve--fence-item-re)
                      (carve--valid-body-prefix-p))
            (goto-char (match-end 0))
            (skip-chars-forward " \t"))
          (and (looking-at carve--quote-prefix-re)
               (>= (seq-count (lambda (c) (eq c ?>)) (match-string 0)) depth)))))))

(defun carve--quote-active-p (depth)
  "Check DEPTH against the quote that owns the open paragraph."
  (let* ((tab-width 4)
         (state (carve--prior-host-state nil))
         (paragraph (carve--replay-paragraph state)))
    (cond
     ((eq paragraph 'quote)
      (and (<= depth (carve--replay-depth state))
           (>= (current-indentation) (or (carve--body-column-at state) 0))))
     ((eq paragraph 'label) (<= (current-indentation) (carve--replay-label state)))
     ((memq paragraph '(definition footnote prose)) nil)
     ((memq paragraph '(attachment div)) t)
     ((save-excursion
        (and carve--host-lines (zerop (forward-line -1))
             (carve--opaque-start (point)))))
     ((and (null paragraph) (carve--replay-bodies state)
           (save-excursion
             (and (zerop (forward-line -1))
                  (not (looking-at "[ \t]*>"))
                  (carve--item-line-p)))))
     (t (and (or (not (carve--paragraph-state t))
                 (carve--continued-quote-p)
                 (carve--item-quote-continuation-p))
             (not (carve--nested-quote-lazy-p)))))))

(defun carve--active-prefix-p (&optional first)
  "Return non-nil if the quote markers here belong to containers.
FIRST is as `carve--item-prefix-active-p' takes it."
  (and (carve--item-prefix-active-p first)
       (let ((depth (carve--quote-depth)))
         (or (zerop depth) (carve--quote-active-p depth)))))

(defun carve--search-div (regexp limit &optional levels)
  "Search for REGEXP before LIMIT, ignoring lazy quote markers and verse.
The match opens LEVELS blocks, 1 when that is nil."
  (let (found)
    (while (and (not found) (re-search-forward regexp limit t))
      (setq found (save-match-data
                    (and (carve--nesting-room-p (or levels 1))
                         (not (carve--verse-line-p))
                         (carve--active-prefix-p)))))
    found))

(defconst carve--div-boundary-re
  (rx line-start (opt (regexp carve--quote-prefix-re))
      (zero-or-more (in " \t")) (regexp carve--div-start-re))
  "A div that interrupts prose at an active prefix (C2-B-119).")

(defvar-local carve--table-row-cache nil
  "The quoted rows looked at so far, as (TICK . TABLE of line start to flag).")

(defun carve--table-row-p ()
  "Return the end of the last pipe when point is on a table row.
A continuation row counts as well, a quoted row on a lazy line does not.  No
inline run crosses the end of a row."
  (save-excursion
    (beginning-of-line)
    (when (carve--table-start)
      (let* ((start (point))
             (pipe (carve--table-start))
             (end (and (not (carve--verse-line-p))
                       (carve--nesting-room-p 0)
                       (save-excursion (goto-char pipe) (carve--table-row-end))))
             (tick (buffer-chars-modified-tick)))
        (when (and end (> (carve--quote-depth) 0))
          (unless (eq tick (car carve--table-row-cache))
            (setq carve--table-row-cache (cons tick (make-hash-table))))
          (let ((known (gethash start (cdr carve--table-row-cache))))
            (unless known
              (setq known (if (carve--active-prefix-p) 'row 'text))
              (puthash start known (cdr carve--table-row-cache)))
            (when (eq known 'text) (setq end nil))))
        end))))

(defvar-local carve--prose-end-cache nil
  "The last prose run found, as ((TICK POINT-MIN LIMIT) BEG . END).")

(defun carve--prose-end (limit)
  "The end of the prose run starting at point, bounded by LIMIT.
A blank line ends it because an inline run does not cross one, and a
fence-shaped line ends it because a fence opens a block wherever it stands.
A table row is a run of its own.  The answer is kept for the next construct in
the same run, so a long paragraph is not walked once per construct."
  (let ((key (list (buffer-chars-modified-tick) (point-min) limit)))
    (unless (and (equal key (car carve--prose-end-cache))
                 (<= (cadr carve--prose-end-cache) (point))
                 (< (point) (cddr carve--prose-end-cache)))
      (setq carve--prose-end-cache
            (cons key (cons (line-beginning-position)
                            (carve--find-prose-end limit)))))
    (cddr carve--prose-end-cache)))

(defun carve--find-prose-end (limit)
  "Walk from the line at point to the end of its prose run, up to LIMIT."
  (save-excursion
    (let ((row (carve--table-row-p)))
      (forward-line 1)
      (while (and (not row)
                  (< (point) limit)
                  (not (looking-at carve--blank-line-re))
                  (not (and (looking-at carve--verbatim-fence-re)
                            (carve--fence-line-opens-p)))
                  (not (and (looking-at carve--div-boundary-re)
                            (carve--active-prefix-p)))
                  (not (and (looking-at carve--comment-fence-re)
                            (carve--active-prefix-p)))
                  (not (carve--table-row-p))
                  (not (carve--metadata-end)))
        (forward-line 1)))
    (min (point) limit)))

(defun carve--syntax-propertize (start end)
  "Write this mode's syntax properties over the region START to END.
Walks blocks, because that is the state the question needs: the body of a
fence is verbatim however many lines it runs for, and an inline run reaches
to the end of its paragraph."
  (save-excursion
    (goto-char start)
    (beginning-of-line)
    ;; Only a narrowed buffer starts inside a block.
    (let ((region (carve--verbatim-region-at (point))))
      (when (and region (< (car region) (point)))
        (unless (carve--save-widened
                  (goto-char (car region))
                  (beginning-of-line)
                  (looking-at carve--comment-fence-re))
          (carve--inert-percent (point) (min end (cdr region))))
        (goto-char (min end (cdr region)))
        (forward-line 1)))
    (while (< (point) end)
      (cond
       ;; A metadata body is not Carve: no `%%' comment in it.
       ((carve--metadata-end)
        (let ((fm (min end (carve--metadata-end))))
          (carve--inert-percent (point) fm)
          (goto-char fm)
          (forward-line 1)))
       ((and (looking-at carve--verbatim-fence-re)
             (carve--fence-line-opens-p))
        (let* ((closer (carve--fence-end (match-beginning 1) (match-string 1)))
               (body (min end (1+ (line-end-position))))
               (body-end (min end (car closer))))
          (carve--inert-percent (point) (match-beginning 1))
          ;; A quote that ends right below its opener leaves no body.
          (carve--inert-percent body (max body body-end))
          (goto-char body-end)
          (forward-line 1)))
       ;; The body of a comment fence is a comment already, so a `%%' inside
       ;; it opening one more changes nothing about how it reads.
       ((and (looking-at carve--comment-fence-re)
             (save-match-data (carve--active-prefix-p)))
        (save-match-data (carve--inert-percent (point) (match-beginning 1)))
        (goto-char (min end (cdr (carve--fence-end (match-beginning 1)
                                                   (match-string 1)))))
        (forward-line 1))
       ((looking-at carve--blank-line-re) (forward-line 1))
       (t (let ((stop (carve--prose-end end)))
            (carve--propertize-prose (point) stop)
            (goto-char stop)))))))

;; `font-lock-beg' and `font-lock-end' are the region an extend function is
;; handed, and font-lock binds them dynamically rather than passing them.  This
;; mode does not require font-lock, so they are declared here.
(defvar font-lock-beg)
(defvar font-lock-end)

(defun carve--unterminated-fence-start (bound)
  "Position of the opener of an unterminated column-zero fence at or before BOUND.
Return nil when no such fence is open there.

WHY IT EXISTS.  An unterminated fence's body reaches the end of the DOCUMENT,
and font-lock hands a matcher a CHUNK.  A chunk that begins inside such a body
has no opener above it to find, so the body would be fontified as ordinary
markup - which is the failure this is here to prevent, and the one a test that
fontifies the whole buffer cannot see.

The answer comes from the cached fence scan, which is valid up to the first
change, so a keystroke does not walk the buffer from the top again."
  (carve--verbatim-scan (min (point-max) (1+ bound)))
  (let ((last (car carve--verbatim-cache)))
    (and last carve--verbatim-open
         (= (car last) carve--verbatim-open)
         (<= (car last) bound)
         (car last))))

(defun carve--extend-region-to-paragraphs ()
  "Widen the font-lock region to whole paragraphs.
Bound to `font-lock-beg\\=' and `font-lock-end\\=', the way this hook is called,
and returns non-nil when it moved either.

WHY.  Three matchers here are multi-line - a backtick run, a `{% ... %}\\='
comment and a `{# ... #}\\=' one may all close on a later line of their
paragraph - and font-lock hands a matcher a CHUNK of the buffer, not the whole
of it.  A chunk that starts inside a run has no opener to find, so the payload
would be fontified as ordinary markup; a chunk that ends before the closer
would make a closed run look unpartnered.  Widening to the paragraph gives
every one of them its opener and its closer."
  (let ((changed nil))
    (save-excursion
      (goto-char font-lock-beg)
      (beginning-of-line)
      ;; A lone `+' above reads this line to decide whether it is a marker.
      (forward-line -1)
      ;; STOP AT AN EMPTY ROW, and never at a fence-shaped one.  Stopping ON
      ;; a fence put the region's first line on a CLOSER, which the matcher
      ;; for fenced blocks then read as an unterminated opener, so the prose
      ;; after a closed block came back as code.  Walking past it lands on the
      ;; block's opener instead, and the matcher pairs the two and moves on.
      (while (and (not (bobp))
                  (not (looking-at carve--blank-line-re))
                  (not (carve--table-row-p)))
        (forward-line -1))
      (when (< (point) font-lock-beg)
        (setq font-lock-beg (point)
              changed t)))
    (save-excursion
      (goto-char font-lock-end)
      (beginning-of-line)
      (let ((stop (carve--prose-end (point-max))))
        (when (> stop font-lock-end)
          (setq font-lock-end stop
                changed t))))
    (when (and carve--table-change
               (<= font-lock-beg carve--table-change font-lock-end))
      (let ((table (carve--table-change-start)))
        (when (and table (< table font-lock-beg))
          (setq font-lock-beg table
                changed t))))
    ;; AN UNTERMINATED FENCE REACHES THE END OF THE DOCUMENT, and a paragraph
    ;; bound is nowhere near far enough.  Widening to paragraphs is right for
    ;; the three inline runs above, all of which stop at a blank line; a fence
    ;; body crosses blank lines by definition, so a region that begins inside
    ;; one is handed no opener and paints the body as ordinary markup.  That is
    ;; the shape a whole-buffer test cannot see, because there the region IS
    ;; the buffer and the bug never fires (markup-carve/emacs-carve#27).
    ;; A metadata block is matched from its first line to its closer, and so
    ;; is a fence, whose closer a region ending inside it would not reach.
    (dolist (pos (list font-lock-beg (max font-lock-beg (1- font-lock-end))))
      (let ((block (carve--verbatim-region-at pos)))
        (when block
          (when (> font-lock-beg (car block))
            (setq font-lock-beg (car block)
                  changed t))
          (when (< font-lock-end (cdr block))
            (setq font-lock-end (cdr block)
                  changed t)))))
    (let ((open (carve--unterminated-fence-start font-lock-end)))
      (when open
        (when (> font-lock-beg open)
          (setq font-lock-beg open
                changed t))
        (when (< font-lock-end (point-max))
          (setq font-lock-end (point-max)
                changed t))))
    changed))

(defun carve--syntax-propertize-extend-region (start end)
  "Widen START back to the block it sits in; return (START . END) or nil.
The pass needs block state, and the cached fence scan supplies it: a START
inside a code or comment block moves to that block's opener, any other START
to the first line of its paragraph.  END moves to the end of its paragraph,
where the closer of a backtick run may be."
  (let ((stop (save-excursion
                (goto-char (max start (1- end)))
                (beginning-of-line)
                (if (or (looking-at carve--blank-line-re)
                        (carve--verbatim-region-at (point)))
                    end
                  (max end (carve--prose-end (point-max))))))
        (new (save-excursion
               (goto-char start)
               (beginning-of-line)
               (let ((region (carve--verbatim-region-at (point))))
                 (cond
                  (region (car region))
                  (t
                   ;; An edit that makes a row ends the prose above it.
                   (when (and (not (bobp)) (carve--table-row-p))
                     (forward-line -1))
                   (while (and (not (bobp))
                               (not (looking-at carve--blank-line-re))
                               (not (carve--table-row-p)))
                     (forward-line -1))
                   (let ((inside (carve--verbatim-region-at (point))))
                     (if inside (car inside) (point)))))))))
    ;; The scan reads the whole buffer, so a block may start before a narrowing.
    (setq new (max new (point-min)))
    (when (or (< new start) (> stop end))
      (cons (min new start) stop))))

;;;; Syntax table

(defvar carve-mode-syntax-table
  (let ((table (make-syntax-table)))
    ;; `%%' begins a line comment; newline ends it.  The two-character
    ;; sequence is expressed with the `1'/`2' comment flags on `%'.
    (modify-syntax-entry ?% ". 12" table)
    (modify-syntax-entry ?\n ">" table)
    ;; Inline comment.
    ;; The same two entries carry the TRAILING `%%' run attached to content,
    ;; which is a construct of its own: `x %% note' hides the rest of its line
    ;; the way a `%%' line does.  It has no font-lock rule and wants none - the
    ;; syntax table has claimed it before the keywords run - so this is where
    ;; the construct is named.  Its payload is inert for the same reason.
    ;; The claim these two entries make is too WIDE on its own - a `%%' inside
    ;; a code span, a link label or a fenced body opened a comment there too -
    ;; and `carve--syntax-propertize' above is what narrows it back to where
    ;; the language has a comment.
    ;; Treat backtick as a string-ish delimiter for code spans.
    (modify-syntax-entry ?` "$" table)
    ;; Underscore and slash are punctuation, not word constituents, so the
    ;; emphasis delimiters behave predictably.
    (modify-syntax-entry ?_ "." table)
    (modify-syntax-entry ?/ "." table)
    ;; Bracket and brace pairs.
    (modify-syntax-entry ?\[ "(]" table)
    (modify-syntax-entry ?\] ")[" table)
    (modify-syntax-entry ?{ "(}" table)
    (modify-syntax-entry ?} "){" table)
    table)
  "Syntax table for `carve-mode'.")

;;;; Imenu

(defun carve--lazy-heading-p (pos)
  "Non-nil when the heading-shaped line at POS continues the text above it."
  (save-excursion (goto-char pos) (carve--paragraph-state)))

(defun carve--imenu-create-index ()
  "Build an imenu index of Carve headings."
  (let (index regions)
    (save-excursion
      (goto-char (point-min))
      (carve--verbatim-scan (point-max))
      (setq regions (reverse carve--verbatim-cache))
      (while (re-search-forward carve--heading-re nil t)
        (while (and regions (<= (cdar regions) (match-beginning 0)))
          (pop regions))
        ;; Skip a heading inside a code or comment block, and a heading-shaped
        ;; lazy line of the text above it (U-001).
        (unless (or (and regions (<= (caar regions) (match-beginning 0)))
                    (save-match-data (carve--lazy-heading-p (match-beginning 0))))
          (let* ((level (length (match-string 1)))
                 (text (string-trim (match-string-no-properties 3)))
                 (label (concat (make-string (1- level) ?\s) text)))
            (push (cons label (match-beginning 3)) index)))))
    (nreverse index)))

;;;; Outline

(defvar outline-heading-alist)

(defconst carve--outline-heading-alist
  (cl-loop for char in '(?= ?#)
           nconc (cl-loop for level from 1 to 6
                          collect (cons (concat (make-string level char) " ")
                                        level)))
  "The heading markers and their levels, for promoting and demoting.")

(defun carve--outline-level ()
  "Return the level of the heading in the match data, its marker length."
  (- (match-end 0) (match-beginning 0) 1))

(defun carve--outline-empty-p ()
  "Non-nil when the marker in the match data has no text behind it.
`outline-regexp' cannot ask: Outline replaces its whole match."
  (save-excursion
    (goto-char (match-end 0))
    (looking-at "[ \t]*$")))

(defun carve--outline-search (&optional bound move backward looking-at)
  "Find the next outline heading, skipping code and comment blocks.
BOUND, MOVE, BACKWARD and LOOKING-AT as `outline-search-function' takes them."
  (if looking-at
      (and (looking-at outline-regexp)
           (save-match-data (not (or (carve--outline-empty-p)
                                     (carve--verbatim-region-at (point))
                                     (carve--lazy-heading-p (point))))))
    (let ((start (point)) found)
      (while (and (not found)
                  (if backward
                      (re-search-backward (concat "^" outline-regexp) bound t)
                    (re-search-forward (concat "^" outline-regexp) bound t)))
        (unless (save-match-data (or (carve--outline-empty-p)
                                     (carve--verbatim-region-at (match-beginning 0))
                                     (carve--lazy-heading-p (match-beginning 0))))
          (setq found t)))
      (unless found
        (if move
            (goto-char (or bound (if backward (point-min) (point-max))))
          (goto-char start)))
      found)))

;;;; Optional preview / compile integration

(defun carve--available-p ()
  "Return non-nil when the Carve command-line tool is on variable `exec-path'."
  (and carve-command (executable-find carve-command)))

(defun carve--include-arguments ()
  "Return the CLI arguments that let includes read this file's directory."
  (when (and buffer-file-name (not (file-remote-p buffer-file-name)))
    (list "--include-root"
          (directory-file-name (file-name-directory buffer-file-name)))))

(defun carve-compile-region (start end)
  "Render the Carve text between START and END with the `carve' CLI.
Output is shown in a `*Carve Output*' buffer, and what the tool reports goes
to `*Carve Diagnostics*'.  In a buffer that visits a file, includes are read
from the directory of that file.  When the tool is not installed or fails,
signal a user error."
  (interactive "r")
  (unless (carve--available-p)
    (user-error "The `%s' command was not found on PATH; cannot preview"
                carve-command))
  (let ((command carve-command)
        (arguments (carve--include-arguments))
        (input (buffer-substring-no-properties start end))
        (out (get-buffer-create "*Carve Output*"))
        (diagnostics (get-buffer-create "*Carve Diagnostics*"))
        (errfile (make-temp-file "carve-preview"))
        (inhibit-read-only t)
        status)
    (unwind-protect
        (progn
          (with-current-buffer out
            (erase-buffer))
          (with-temp-buffer
            (insert input)
            (setq status (apply #'call-process-region (point-min) (point-max)
                                command nil (list out errfile) nil arguments)))
          (with-current-buffer diagnostics
            (erase-buffer)
            (insert-file-contents errfile)))
      (delete-file errfile))
    (display-buffer (if (and (not (eq status 0)) (zerop (buffer-size out)))
                        diagnostics
                      out))
    (cond ((not (eq status 0))
           (user-error "Carve preview failed (exit %s); see *Carve Diagnostics*"
                       status))
          ((> (buffer-size diagnostics) 0)
           (message "Carve reported diagnostics; see *Carve Diagnostics*")))))

(defun carve-preview-buffer ()
  "Render the whole buffer with the `carve' CLI via `carve-compile-region'."
  (interactive)
  (carve-compile-region (point-min) (point-max)))

;;;; Import from other markup formats

(defcustom carve-import-formats
  '(("md" . "markdown") ("markdown" . "markdown") ("mdown" . "markdown")
    ("html" . "html") ("htm" . "html")
    ("djot" . "djot") ("dj" . "djot")
    ("bbcode" . "bbcode") ("bb" . "bbcode"))
  "Alist mapping a source file extension to a `carve import --from' format.
Used by `carve-import-file' to pick the source format."
  :type '(alist :key-type string :value-type string)
  :group 'carve)

(defun carve--import-format (file)
  "Return the `carve import' format for FILE by extension, or nil."
  (let ((ext (file-name-extension file)))
    (and ext (cdr (assoc (downcase ext) carve-import-formats)))))

(defun carve--import-target (file)
  "Return the sibling `.crv' path that `carve-import-file' writes for FILE."
  (concat (file-name-sans-extension file) ".crv"))

(defun carve--import-read-args (ask-format)
  "Read the arguments of `carve-import-file'.
When ASK-FORMAT is non-nil, prompt for the source format."
  (let* ((current (buffer-file-name))
         (file (if (and current (carve--import-format current))
                   current
                 (read-file-name "Import file: " nil nil t)))
         (format (and (or ask-format (not (carve--import-format file)))
                      (completing-read
                       "Source format: "
                       (delete-dups (mapcar #'cdr carve-import-formats))
                       nil t nil nil (carve--import-format file)))))
    (list file format)))

;;;###autoload
(defun carve-import-file (file &optional format)
  "Convert FILE to a sibling `.crv' file with `carve import' and visit it.
FORMAT is the source format (markdown, html, djot or bbcode); when nil it
is derived from the extension via `carve-import-formats'.  Interactively,
FILE defaults to the current buffer's file when it has a known extension,
and a prefix argument prompts for FORMAT.  CLI errors are shown in the
`*Carve Import*' buffer."
  (interactive (carve--import-read-args current-prefix-arg))
  (let* ((command carve-command)
         (file (expand-file-name file))
         (format (or format (carve--import-format file)
                     (user-error "Unknown source format for %s" file)))
         (target (carve--import-target file))
         (target-buf (get-file-buffer target)))
    (unless (carve--available-p)
      (user-error "The `%s' command was not found on PATH; cannot import"
                  carve-command))
    (when (string= file target)
      (user-error "%s is already a Carve file" file))
    (when (and (or (file-exists-p target)
                   (and target-buf (buffer-modified-p target-buf)))
               (not (y-or-n-p (format "%s exists; overwrite? " target))))
      (user-error "Import canceled"))
    (let ((errfile (make-temp-file "carve-import"))
          (coding-system-for-read 'utf-8)
          (coding-system-for-write 'utf-8-unix))
      (unwind-protect
          (with-temp-buffer
            (let ((status (call-process command nil
                                        (list (current-buffer) errfile) nil
                                        "import" "--from" format
                                        ;; Unibyte, so the UTF-8 binding
                                        ;; above does not re-encode it.
                                        (encode-coding-string
                                         file
                                         (or file-name-coding-system
                                             default-file-name-coding-system)))))
              (if (and (eq status 0) (> (buffer-size) 0))
                  (write-region nil nil target nil 'silent)
                (let ((stdout (buffer-string)))
                  (with-current-buffer (get-buffer-create "*Carve Import*")
                    (let ((inhibit-read-only t))
                      (erase-buffer)
                      (insert-file-contents errfile)
                      (goto-char (point-max))
                      (insert stdout)
                      (display-buffer (current-buffer)))))
                (if (eq status 0)
                    ;; carve-js 0.1.7's npm bin exits 0 without running.
                    (user-error "`%s import' printed nothing; is it the Carve CLI?"
                                command)
                  (user-error "Carve import failed (exit %s); see *Carve Import*"
                              status)))))
        (delete-file errfile)))
    (when target-buf
      (with-current-buffer target-buf (revert-buffer t t t)))
    (find-file target)
    target))

;;;; Keymap

(defvar carve-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c C-c") #'carve-preview-buffer)
    (define-key map (kbd "C-c C-r") #'carve-compile-region)
    map)
  "Keymap for `carve-mode'.")

;;;; Mode definition

(defun carve-mode-unload-function ()
  "Take back the advice of `carve-mode' when the library is unloaded."
  (advice-remove 'fill-region #'carve--fill-region)
  nil)

;;;###autoload
(define-derived-mode carve-mode text-mode "Carve"
  "Major mode for editing Carve markup files.

\\{carve-mode-map}"
  :group 'carve
  (setq-local font-lock-defaults
              '(carve-font-lock-keywords nil nil nil nil
                (font-lock-multiline . t)))
  (setq-local font-lock-multiline t)
  (setq-local font-lock-extra-managed-props
              (cons 'carve-fence-body font-lock-extra-managed-props))
  (add-hook 'font-lock-extend-region-functions
            #'carve--extend-region-to-paragraphs nil t)
  (setq-local syntax-propertize-function #'carve--syntax-propertize)
  (setq-local syntax-propertize-extend-region-functions
              (list #'carve--syntax-propertize-extend-region))
  (setq-local comment-start "%% ")
  (setq-local comment-start-skip "%%+[ \t]*")
  (setq-local comment-end "")
  (setq-local imenu-create-index-function #'carve--imenu-create-index)
  ;; Outline support keyed on headings: one to six `=' or `#' and a space,
  ;; outside code and comment blocks.  Promoting replaces the whole match by
  ;; that of another heading, so indented headings are left to Imenu.
  (setq-local outline-regexp
              (rx (or (** 1 6 ?=) (** 1 6 ?#)) " "))
  (setq-local outline-heading-alist carve--outline-heading-alist)
  (setq-local outline-level #'carve--outline-level)
  (when (boundp 'outline-search-function)
    (setq-local outline-search-function #'carve--outline-search))
  (add-hook 'after-change-functions #'carve--verbatim-invalidate nil t)
  (add-hook 'before-change-functions #'carve--invalidate-hosts nil t)
  (setq-local paragraph-start carve--paragraph-start)
  (setq-local paragraph-separate carve--paragraph-separate)
  (setq-local fill-paragraph-function #'carve-fill-paragraph)
  (setq-local normal-auto-fill-function #'carve--auto-fill)
  ;; `fill-region' has no hook of its own, and `M-q' on a selection calls it.
  (advice-add 'fill-region :around #'carve--fill-region)
  (setq-local adaptive-fill-function #'carve--adaptive-fill)
  (setq-local adaptive-fill-regexp "[ \t]*")
  (setq-local adaptive-fill-first-line-regexp
              (concat "\\`\\(?:" carve--quote-prefix-re "\\)?[ \t]*\\'")))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.crv\\'" . carve-mode))

(provide 'carve-mode)

;;; carve-mode.el ends here
