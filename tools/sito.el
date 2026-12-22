;;; sito.el --- The guide, as a site  -*- lexical-binding: t; -*-

;;; Commentary:
;; The site is the guide (guida/*.org), one page a chapter, written by Org's own HTML export,
;; as those of the others.  The colours are Ocra's (ocra.css, which ocra writes), and site/style.css
;; only says where things go.
;;
;;   nix build ./test#site
;;
;; It writes into _build/taccuino: guida/README.org is index.html.

;;; Code:

(require 'ox-html)
(require 'seq)

(defconst taccuino-sito-root
  (expand-file-name "../" (file-name-directory (or load-file-name buffer-file-name)))
  "The repository.")

(defconst taccuino-sito-dest
  (expand-file-name "_build/taccuino/" taccuino-sito-root)
  "Where the site is written.")

(defconst taccuino-sito-head
  (concat "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
          "<link rel=\"stylesheet\" href=\"ocra.css\">\n"
          "<link rel=\"stylesheet\" href=\"style.css\">")
  "What every page has in its head.")

(defconst taccuino-sito-pages
  '(("README" . "Taccuino") ("01-prendere" . "Prenderne una") ("02-dare" . "Darne una"))
  "The chapters, by the name of their file, and what the way to each says.")

(defun taccuino-sito-preamble (file)
  "What the page of FILE has on top: the way to every page, and to the repository."
  (concat "<nav>"
          (mapconcat (pcase-lambda (`(,base . ,said))
                       (format "<a href=\"%s\"%s>%s</a>" (taccuino-sito--page base)
                               (if (equal base (file-name-base file)) " aria-current=\"page\"" "")
                               said))
                     taccuino-sito-pages "\n")
          "\n<a href=\"https://github.com/avit-io/taccuino\">GitHub</a></nav>"))

(defun taccuino-sito--index-p (file)
  "Non-nil if FILE is the chapter that becomes the index."
  (equal (file-name-base file) "README"))

(defun taccuino-sito--page (file)
  "The name of the page of FILE, a chapter of the guide."
  (concat (if (taccuino-sito--index-p file) "index" (file-name-base file)) ".html"))

(defun taccuino-sito--html (file)
  "FILE, a chapter in Org, as the text of its page."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((default-directory (file-name-directory file))
          (org-export-use-babel nil)
          (org-html-htmlize-output-type nil))
      (delay-mode-hooks (org-mode))
      (org-export-as
       'html nil nil nil
       (list :language "it"
             :html-doctype "html5"
             :html-html5-fancy t
             :html-head taccuino-sito-head
             :html-head-include-default-style nil
             :html-head-include-scripts nil
             :html-preamble (taccuino-sito-preamble file)
             :html-postamble nil
             :section-numbers nil
             :with-toc (if (taccuino-sito--index-p file) nil 2))))))

(defun taccuino-sito--linked (html)
  "HTML with the links to the README pointing to the index, which is where it is."
  (replace-regexp-in-string "href=\"README\\.html" "href=\"index.html" html t t))

;; Nix as Ocra colours code: a value, what is applied, the structure, a comment.  By its words, not
;; by a parser: it is for the examples of the guide.
(defconst taccuino-sito-nix
  '(("#.*$" . "syn-comment")
    ("\"[^\"\n]*\"" . "syn-value")
    ("\\./[-./a-z]*\\|\\_<\\(?:true\\|false\\)\\_>" . "syn-value")
    ("\\_<\\(?:let\\|in\\|inherit\\)\\_>" . "syn-keyword")
    ("\\_<taccuino\\.lib\\.compose\\_>" . "syn-apply")
    ("[][{}();]" . "syn-paren"))
  "What is coloured in an example of Nix: (REGEXP . CLASS), the first that is.")

(defun taccuino-sito--nix (code)
  "CODE, Nix as text of a page, with the classes of `taccuino-sito-nix'."
  (let ((any (mapconcat (lambda (rule) (concat "\\(?:" (car rule) "\\)")) taccuino-sito-nix "\\|"))
        (case-fold-search nil))
    (with-syntax-table (let ((table (make-syntax-table)))
                         (modify-syntax-entry ?- "_" table)
                         table)
      (replace-regexp-in-string
       any
       (lambda (found)
         (let ((rule (seq-find (lambda (rule) (string-match-p (concat "\\`\\(?:" (car rule) "\\)\\'") found))
                               taccuino-sito-nix)))
           (format "<span class=\"%s\">%s</span>" (cdr rule) found)))
       code t t))))

(defun taccuino-sito--coloured (html)
  "HTML with its examples of Nix coloured."
  (replace-regexp-in-string
   "\\(<pre class=\"src src-nix\"[^>]*>\\)\\(\\(?:.\\|\n\\)*?\\)</pre>"
   (lambda (found)
     (string-match "\\`\\(<pre[^>]*>\\)\\(\\(?:.\\|\n\\)*\\)</pre>\\'" found)
     (let ((head (match-string 1 found)) (code (match-string 2 found)))
       (concat head (taccuino-sito--nix code) "</pre>")))
   html t t))

(defun taccuino-sito--drawn (html)
  "HTML with the drawing in it, not beside it: so it has the colours of the page."
  (replace-regexp-in-string
   "<\\(?:img\\|object\\)[^>]*flusso\\.svg[^>]*>\\(?:[^<]*</object>\\)?"
   (with-temp-buffer
     (insert-file-contents (expand-file-name "guida/flusso.svg" taccuino-sito-root))
     (buffer-string))
   html t t))

(defun taccuino-sito-build ()
  "Write the site: a page for every chapter, and the style."
  (make-directory taccuino-sito-dest t)
  (dolist (file (directory-files (expand-file-name "guida" taccuino-sito-root) t "\\.org\\'"))
    (let ((page (expand-file-name (taccuino-sito--page file) taccuino-sito-dest))
          (html (taccuino-sito--drawn (taccuino-sito--coloured (taccuino-sito--linked (taccuino-sito--html file))))))
      (with-temp-file page (insert html))
      (message "%s" (file-name-nondirectory page))))
  (copy-file (expand-file-name "site/style.css" taccuino-sito-root)
             (expand-file-name "style.css" taccuino-sito-dest)
             t))

(provide 'sito)

;;; sito.el ends here
