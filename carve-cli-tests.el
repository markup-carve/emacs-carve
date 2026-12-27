;;; carve-cli-tests.el --- Tests against a Carve 0.2 `carve' CLI -*- lexical-binding: t; -*-

;;; Commentary:

;; The preview and import commands shell out to the `carve' CLI.  These tests
;; run them against a real one and skip when none is on `exec-path', unless
;; CARVE_REQUIRE_CLI is set: CI builds carve-js `main' at a pinned commit and
;; sets it, so a missing CLI there fails instead of passing silently.

;;; Code:

(require 'ert)
(require 'carve-mode)

(defun carve-cli-tests--skip-unless-cli ()
  "Skip the current test unless a Carve 0.2 CLI is available."
  (let ((supported
         (and (carve--available-p)
              (with-temp-buffer
                (insert "# Probe\n")
                (let ((status (call-process-region
                               (point-min) (point-max) carve-command t '(t nil) nil
                               "import" "--from" "markdown" "-")))
                  (and (eq status 0)
                       (equal (buffer-string) "= Probe\n")))))))
    (cond
     (supported t)
     ((getenv "CARVE_REQUIRE_CLI")
      (ert-fail (format "CARVE_REQUIRE_CLI is set but `%s import --from markdown' did not convert Markdown"
                        carve-command)))
     (t (ert-skip "No CLI with Carve 0.2 import support on exec-path")))))

(ert-deftest carve-cli-test-preview-renders-with-the-0.2-engine ()
  "`carve-preview-buffer' renders through the CLI's default `render' command."
  (carve-cli-tests--skip-unless-cli)
  (with-temp-buffer
    (insert "== Section\n\nSome /text/.\n")
    (carve-mode)
    (let ((display-buffer-overriding-action '(display-buffer-no-window)))
      (carve-preview-buffer)))
  (with-current-buffer "*Carve Output*"
    (should (string-match-p "<h2>Section</h2>" (buffer-string)))
    (should (string-match-p "<em>text</em>" (buffer-string)))))

(ert-deftest carve-cli-test-preview-resolves-an-include-beside-the-file ()
  "An include is read from the directory of the visited file."
  (carve-cli-tests--skip-unless-cli)
  (let ((dir (file-name-as-directory (make-temp-file "carve-cli" t))))
    (unwind-protect
        (progn
          (write-region "Included /text/.\n" nil (concat dir "part.crv"))
          (with-temp-buffer
            (insert "{{ part.crv }}\n")
            (carve-mode)
            (setq buffer-file-name (concat dir "main.crv"))
            (let ((display-buffer-overriding-action '(display-buffer-no-window)))
              (unwind-protect (carve-preview-buffer)
                (setq buffer-file-name nil))))
          (with-current-buffer "*Carve Output*"
            (should (string-match-p "Included <em>text</em>" (buffer-string)))))
      (delete-directory dir t))))

(ert-deftest carve-cli-test-import-runs-the-0.2-import-command ()
  "`carve-import-file' converts Markdown with `carve import --from markdown'."
  (carve-cli-tests--skip-unless-cli)
  (let* ((dir (file-name-as-directory (make-temp-file "carve-cli" t)))
         (src (expand-file-name "doc.md" dir)))
    (unwind-protect
        (progn
          (write-region "# Hello *world*\n" nil src)
          (let ((display-buffer-overriding-action '(display-buffer-no-window)))
            (carve-import-file src))
          (should (equal (buffer-string) "= Hello /world/\n")))
      (dolist (buf (buffer-list))
        (let ((f (buffer-file-name buf)))
          (when (and f (string-prefix-p dir f))
            (kill-buffer buf))))
      (delete-directory dir t))))

(provide 'carve-cli-tests)

;;; carve-cli-tests.el ends here
