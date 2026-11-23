;;; init.el --- Emacs on the built-ins, plus a few packages  -*- lexical-binding: t; -*-

;;; Commentary:

;; Emacs 30 and 31 include eglot, tree-sitter, and use-package. This file
;; configures those, and adds the packages that are not in core:
;;
;; - Sly and paredit, for Lisp
;; - Magit
;; - markdown-mode
;; - The Vertico + Orderless + Consult search stack, which runs the installed
;;   rg and fd from the minibuffer, with Marginalia, Embark, and Avy
;; - Corfu + Cape, for completion at point
;; - eat, for a bash inside a frame
;; - elfeed with elfeed-org, for the feeds in elfeed.org
;;
;; Gnus, EWW, and the rest of the mail and web stack are built in.
;; setup-emacs.sh installs the added packages from `package-selected-packages'.
;;
;; eglot finds the language servers on PATH. The setup-*.sh scripts put them
;; there: clangd, basedpyright, gopls, and jdtls. Nothing here names a server
;; path.
;;
;; Generated files go under ~/.local/state/emacs/, so ~/.config/emacs/ holds
;; the tracked init, the package directory, and the tree-sitter grammars.
;; early-init.el sends the native-compilation cache there as well.

;;; Code:

;;;; Generated files

(defconst my/state-dir
  (expand-file-name "emacs/" (or (getenv "XDG_STATE_HOME") "~/.local/state/"))
  "Where Emacs writes what it generates: backups, auto-saves, custom-file.")
(make-directory my/state-dir t)

;; custom.el loads before the Packages section, which then overrides the one
;; value package.el saves there: `package-selected-packages'.
(setopt custom-file (expand-file-name "custom.el" my/state-dir))
(load custom-file 'noerror 'nomessage)

(setopt backup-directory-alist `(("." . ,(expand-file-name "backup/" my/state-dir)))
        auto-save-file-name-transforms `((".*" ,(expand-file-name "auto-save/" my/state-dir) t))
        auto-save-list-file-prefix (expand-file-name "auto-save-list/" my/state-dir)
        create-lockfiles nil
        recentf-save-file (expand-file-name "recentf" my/state-dir)
        savehist-file (expand-file-name "history" my/state-dir)
        save-place-file (expand-file-name "places" my/state-dir)
        eshell-directory-name (expand-file-name "eshell/" my/state-dir)
        bookmark-default-file (expand-file-name "bookmarks.eld" my/state-dir)
        eww-bookmarks-directory my/state-dir
        project-list-file (expand-file-name "projects.eld" my/state-dir)
        nsm-settings-file (expand-file-name "network-security.eld" my/state-dir)
        transient-history-file (expand-file-name "transient/history.el" my/state-dir)
        transient-levels-file (expand-file-name "transient/levels.el" my/state-dir)
        transient-values-file (expand-file-name "transient/values.el" my/state-dir)
        tramp-persistency-file-name (expand-file-name "tramp" my/state-dir)
        ;; This holds cookies, the cache, and the history of every URL that
        ;; Emacs fetches.
        url-configuration-directory (expand-file-name "url/" my/state-dir))

;; A file opened as another user, through /sudo:: or a sudo hop, keeps no
;; backup and no auto-save. Both go under `my/state-dir', so the copy of a file
;; that only root may read would belong to you.
(defun my/su-file-p (file)
  "Return non-nil when FILE opens through su, sudo, sudoedit, or doas."
  (member (file-remote-p file 'method) '("su" "sudo" "sudoedit" "doas")))

(defun my/backup-enable-p (name)
  "Back up NAME as `normal-backup-enable-predicate' does, unless it is a su file."
  (and (normal-backup-enable-predicate name) (not (my/su-file-p name))))
(setq backup-enable-predicate #'my/backup-enable-p)

(defun my/su-no-auto-save ()
  "Turn auto-save off in a buffer that visits a su file."
  (when (and buffer-file-name (my/su-file-p buffer-file-name))
    (auto-save-mode -1)))
(add-hook 'find-file-hook #'my/su-no-auto-save)

;;;; Packages

;; This runs after package.el loads. The load takes time at startup, and
;; nothing here needs it until you install.
(with-eval-after-load 'package
  (add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t))
;; This goes through Custom, not setopt. custom.el holds the saved value in
;; the `user' theme, and every `enable-theme' call re-applies that theme.
;; use-package and Modus both make such a call. A Custom set replaces the
;; theme value. setopt does not, so the first `enable-theme' would overwrite
;; its value.
(customize-set-variable
 'package-selected-packages
 '(avy cape consult corfu dape diff-hl eat elfeed elfeed-org embark
   embark-consult exec-path-from-shell magit marginalia markdown-mode orderless
   paredit q-mode sly vertico))

;; use-package is built in. Nothing here uses :ensure. The setup script
;; installs the packages, and a missing package logs a warning and does not
;; stop the load.
;; M-x use-package-report measures load times when a package seems slow.
(require 'use-package)

;; A daemon under launchd starts from launchd's environment, not the login
;; shell's. So eglot finds no language server, and consult finds no rg or fd.
;; This copies PATH across, and KDB_QUERY_DIR, which kdb.el reads. The eat
;; shell is not a login shell, so it reads only what the daemon passes on. The
;; rest of the list is what .bash_profile exports for the .aliases and
;; .helpers functions. A terminal frame inherits the shell already, hence the
;; guard.
(use-package exec-path-from-shell
  :if (or (daemonp) (memq window-system '(ns mac)))
  :custom
  (exec-path-from-shell-variables
   '("PATH" "MANPATH" "KDB_QUERY_DIR" "WORKSPACE" "ORG_DIR" "IDENTITY" "YK_PUBKEY"
     "EDITOR" "VISUAL" "GIT_EDITOR"))
  ;; The shell is a login shell, not an interactive one: .bash_profile sets
  ;; the variables, and .bashrc would add two seconds to the start.
  (exec-path-from-shell-arguments '("-l"))
  :config
  (exec-path-from-shell-initialize)
  ;; SSH_AUTH_SOCK cannot come from that login shell: .bashrc exports it,
  ;; and .bashrc returns at once when the shell is not interactive. gpg-agent
  ;; names the socket itself. Without this, git over ssh reaches the launchd
  ;; agent, which holds no card key.
  (when-let* ((gpgconf (executable-find "gpgconf"))
              (sock (car (ignore-errors
                           (process-lines gpgconf "--list-dirs" "agent-ssh-socket")))))
    (setenv "SSH_AUTH_SOCK" sock)))

;;;; Defaults

(setopt inhibit-startup-screen t
        initial-scratch-message nil
        ring-bell-function #'ignore
        use-short-answers t
        indent-tabs-mode nil
        tab-width 4
        fill-column 100
        sentence-end-double-space nil
        require-final-newline t
        scroll-conservatively 101
        ;; A language server answers in one chunk, not sixteen.
        read-process-output-max (* 1024 1024)
        ;; The async compiler logs its warnings, and does not raise a window.
        native-comp-async-report-warnings-errors 'silent
        ;; A kill saves the clipboard to the ring first, so a copy from another
        ;; program is not lost. A kill that repeats the last entry adds none.
        save-interprogram-paste-before-kill t
        kill-do-not-save-duplicates t
        ;; Auto-revert uses file notifications, not a poll every five seconds.
        auto-revert-avoid-polling t
        ;; find-file does not ping a word that looks like a host name.
        ffap-machine-p-known 'reject
        ;; A split rebalances its siblings.
        window-combination-resize t
        ;; Embark and Consult commands run from inside the minibuffer.
        enable-recursive-minibuffers t
        ;; TAB completes at point once the line is indented.
        tab-always-indent 'complete
        ;; The gutter keeps its width at line 100.
        display-line-numbers-width 3
        show-paren-delay 0
        ;; The opening paren of an off-screen pair shows in an overlay.
        show-paren-context-when-offscreen 'overlay
        ;; The fringe marks the top and the bottom of the buffer.
        indicate-buffer-boundaries 'left
        ;; A trackpad tilt scrolls horizontally, in a graphical frame.
        mouse-wheel-tilt-scroll t
        mouse-wheel-flip-direction t
        ;; The mode line shows the project name.
        project-mode-line t
        ;; C-x p k prints the buffers it is about to kill before it asks.
        project-kill-buffers-display-buffer-list t
        recentf-max-saved-items 200
        ;; With the *eldoc* buffer shown (C-h .), eldoc skips the echo area.
        eldoc-echo-area-prefer-doc-buffer t
        ;; Compile output follows until the first error.
        compilation-scroll-output 'first-error
        ;; init.el and the files beside it are symlinks into the dotfiles
        ;; repository, and git tracks the target, so vc asks on every visit.
        vc-follow-symlinks t
        ;; Git is the only backend in use, and vc probes each one on a visit.
        vc-handled-backends '(Git)
        ;; A delete is recoverable: macOS moves the file to ~/.Trash, and Linux
        ;; moves it to the freedesktop trash.
        delete-by-moving-to-trash t
        ;; The trash is local, so the move would first copy a remote file here.
        remote-file-name-inhibit-delete-by-moving-to-trash t
        ;; The help window takes focus, so q closes it without a C-x o first.
        help-window-select t
        ;; savehist keeps the search rings across a restart. It does not keep
        ;; the kill ring: the ring holds what the clipboard held, passwords
        ;; too, and the file is cleartext.
        history-length 300
        savehist-additional-variables '(search-ring regexp-search-ring)
        ;; Dired and the buffer list revert too, not files alone.
        global-auto-revert-non-file-buffers t
        ;; C-u C-SPC, then C-SPC again, goes back through the mark ring.
        set-mark-command-repeat-pop t)

;; Text is left-to-right in every buffer, so redisplay skips the bidirectional
;; analysis. That matters on long lines such as logs and JSON.
(setq-default bidi-paragraph-direction 'left-to-right)
(setq bidi-inhibit-bpa t)

;; A file of very long lines, such as a log or minified JSON, opens with the
;; slow minor modes off.
(global-so-long-mode 1)

(savehist-mode 1)
;; recentf cleans the list once, when Emacs is first idle, not when the mode
;; starts. early-init.el removes the file-name handlers for the whole of
;; startup. So during startup no path is remote, and a cleanup would remove
;; every /ssh: entry. With the handlers, a remote entry loads TRAMP. That load
;; takes time, so it runs later, not at the start.
(declare-function recentf-cleanup "recentf")
(setopt recentf-auto-cleanup 'never)
(recentf-mode 1)
(run-with-idle-timer 10 nil #'recentf-cleanup)
(save-place-mode 1)
(global-auto-revert-mode 1)
(delete-selection-mode 1)
(column-number-mode 1)
(electric-pair-mode 1)
(minibuffer-depth-indicate-mode 1)
;; C-x o o o cycles windows, and C-x { { { resizes: the built-in repeat maps.
(repeat-mode 1)
;; C-c <left> restores the window layout that a Magit or compile window
;; replaces.
(winner-mode 1)
(global-hl-line-mode 1)
;; Both have no effect on a tty.
(pixel-scroll-precision-mode 1)
(context-menu-mode 1)
(blink-cursor-mode -1)
;; C-<arrows> move between windows, so C-<left> and C-<right> move windows, not
;; words. M-b and M-f move by word. tmux binds no C-<arrow>, so the keys reach
;; Emacs.
(windmove-default-keybindings 'control)
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
;; Trailing whitespace shows in code, and M-x delete-trailing-whitespace
;; strips it. A save changes only the lines you edit.
(defun my/show-trailing-whitespace ()
  "Highlight trailing whitespace in this buffer."
  (setq show-trailing-whitespace t))
(add-hook 'prog-mode-hook #'my/show-trailing-whitespace)
;; M-f, M-b, and M-d stop inside camelCase, which is common in Java and Go
;; names.
(add-hook 'prog-mode-hook #'subword-mode)
;; A URL in a comment becomes a button, and RET on it opens EWW.
(add-hook 'prog-mode-hook #'goto-address-prog-mode)
;; flymake byte-compiles the buffer and runs checkdoc, so a free variable or a
;; malformed docstring shows while you edit this file and lisp/kdb.el.
(add-hook 'emacs-lisp-mode-hook #'flymake-mode)
;; C-c D copies the line, or the region, below itself.
(keymap-global-set "C-c D" #'duplicate-dwim)
;; Go, Bazel, and cargo colour their output.
(add-hook 'compilation-filter-hook #'ansi-color-compilation-filter)

;; A terminal frame draws a menu-bar line otherwise, so this is not GUI-only.
(menu-bar-mode -1)

;; Emacs includes Modus, and every face pair meets WCAG AAA contrast. The
;; tinted variant gives the light background a warm tint, which keeps the
;; contrast and reduces the glare. modus-vivendi is the dark counterpart, and
;; M-x modus-themes-toggle switches between the two.
;; Prose uses a proportional face, so org tables and source blocks lose their
;; alignment unless those faces keep a fixed pitch. Modus reads the option when
;; the theme loads, hence the order here.
(setopt modus-themes-to-toggle '(modus-operandi-tinted modus-vivendi)
        modus-themes-mixed-fonts t)
(load-theme 'modus-operandi-tinted :no-confirm)

;; A build with no GUI, such as Debian's emacs-nox, does not define it. The
;; call runs only on a graphical frame.
(declare-function scroll-bar-mode "scroll-bar")
(defun my/apply-frame-settings (&optional frame)
  "Apply what depends on the frame: bars, font, and the theme's faces.
A daemon loads the init with no frame, so `display-graphic-p' is false
there and Emacs computes the theme's faces for a dumb terminal. Every
frame that `emacsclient' creates later needs this run for it."
  (with-selected-frame (or frame (selected-frame))
    (when (display-graphic-p)
      (tool-bar-mode -1)
      (scroll-bar-mode -1)
      ;; This is the family that the terminal uses and install.sh installs.
      ;; `fixed-pitch' needs it too. Org tables and source blocks inherit that
      ;; face, and its own default names the generic "Monospace", which macOS
      ;; resolves to Courier. Leave the height off, so it tracks `default'.
      (when (member "0xProto Nerd Font Mono" (font-family-list))
        (set-face-attribute 'default nil :family "0xProto Nerd Font Mono" :height 130)
        (set-face-attribute 'fixed-pitch nil :family "0xProto Nerd Font Mono")))
    (when (daemonp)
      (enable-theme 'modus-operandi-tinted))))

(if (daemonp)
    (add-hook 'server-after-make-frame-hook #'my/apply-frame-settings)
  (my/apply-frame-settings))

;; Prose reads better in a proportional face. `variable-pitch' names the
;; generic family "Sans Serif", and each platform resolves that itself. macOS
;; gives Helvetica, and Linux gives the fontconfig sans alias. So no font name
;; belongs here, and the two machines need no branch. A code buffer keeps the
;; `default' face, and stays 0xProto.
(defconst my/data-text-modes '(yaml-ts-mode toml-ts-mode)
  "Modes that derive from `text-mode' but hold data, not prose.")

(defun my/prose-setup ()
  "Give a prose buffer its proportional face, its wrapping, and its buttons."
  (unless (apply #'derived-mode-p my/data-text-modes)
    (variable-pitch-mode 1)
    ;; Prose wraps at the window edge, and a wrapped line keeps the indent of
    ;; its list marker.
    (visual-line-mode 1)
    (visual-wrap-prefix-mode 1)
    ;; A URL in prose becomes a button, and RET on it opens EWW.
    (goto-address-mode 1)))
(add-hook 'text-mode-hook #'my/prose-setup)

;; A YAML or TOML file is code in all but its parent mode, so it gets the
;; prog-mode setup.
(dolist (mode my/data-text-modes)
  (dolist (fn '(display-line-numbers-mode my/show-trailing-whitespace
                subword-mode goto-address-prog-mode))
    (add-hook (intern (format "%s-hook" mode)) fn)))

;;;; Terminal frames

;; A terminal frame comes from emacsclient -t or emacs -nw. Ghostty and tmux
;; both use the xterm control sequences, so the xterm terminal init applies.
(xterm-mouse-mode 1)
;; term/xterm.el loads when the first terminal frame opens, and reads these
;; right after. setSelection makes a kill reach the system clipboard through
;; OSC 52, which tmux (set-clipboard on) and ssh both forward. modifyOtherKeys
;; requests C-; and C-M-x. The default `check' queries the terminal, and a
;; terminal inside tmux does not reply, hence the explicit list. The request
;; alone is not enough: tmux drops the modifier unless `extended-keys' is on,
;; which tmux.conf sets.
(with-eval-after-load 'xterm
  (setopt xterm-set-window-title t
          xterm-extra-capabilities '(modifyOtherKeys setSelection)))

;;;; Dired

;; A copy or rename in one Dired window targets the other. A directory opens
;; in the same buffer. A revisit shows the current listing.
(use-package dired
  :custom
  (dired-dwim-target t)
  (dired-kill-when-opening-new-dired-buffer t)
  (dired-auto-revert-buffer t))

;;;; Remote files: TRAMP

;; C-x C-f /ssh:<host>:<path> opens a file on another machine. The host's login
;; PATH comes first. TRAMP's own list has no ~/.local/bin, ~/go/bin, or
;; ~/.cargo/bin, where .bash_profile puts ruff, gopls, and the other tools that
;; eglot and the formatters run.
;; A process on the host, such as a language server or a git call from Magit,
;; gets its own ssh on TRAMP's shared connection. No remote shell starts it.
;; Such a process cannot answer a PIN or a touch prompt. The shared connection
;; is already authenticated. A multi-hop or sudo path uses the shell.
(defvar tramp-remote-path)
(with-eval-after-load 'tramp
  (add-to-list 'tramp-remote-path 'tramp-own-remote-path)
  (connection-local-set-profile-variables
   'my/tramp-direct-async '((tramp-direct-async-process . t)))
  (connection-local-set-profiles
   '(:application tramp :protocol "ssh") 'my/tramp-direct-async))

;;;; isearch

;; The prompt shows a match count, and a search continues through C-a, C-e,
;; and a scroll. C-r during a forward search goes to the previous match at
;; once.
(use-package isearch
  :bind (:map isearch-mode-map
              ("C-." . isearch-forward-thing-at-point))
  :custom
  (isearch-lazy-count t)
  (lazy-count-prefix-format "(%s/%s) ")
  (isearch-allow-motion t)
  (isearch-allow-scroll t)
  (isearch-repeat-on-direction-change t)
  (isearch-wrap-pause 'no-ding)
  ;; A space matches a hyphen, an underscore, or a newline, so "foo bar" finds
  ;; foo-bar and foo_bar. M-s SPC turns it off for one search.
  (search-whitespace-regexp "[-_ \t\n]+"))

;;;; Completion: Vertico + Orderless + Consult

;; The minibuffer is the fuzzy picker, so fzf stays in the shell. Consult runs
;; the installed rg and fd, with a live preview, which is what telescope does
;; for Neovim.
(use-package vertico
  :init (vertico-mode 1))

;; Edit a path by component: DEL deletes a whole directory at the end, and a
;; `~/' or `/' typed mid-path clears what it shadows.
(use-package vertico-directory
  :after vertico
  :bind (:map vertico-map
              ("RET"   . vertico-directory-enter)
              ("DEL"   . vertico-directory-delete-char)
              ("M-DEL" . vertico-directory-delete-word))
  :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))

(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  ;; Files complete on the path prefix first, or `~/.co' would match everything.
  (completion-category-overrides '((file (styles basic partial-completion)))))

(defvar consult-project-function)
(defvar consult-source-buffer)
(defvar consult-source-project-buffer)
(declare-function consult--buffer-pair "consult")
(declare-function consult--buffer-query "consult")
(declare-function consult--buffer-state "consult")
(declare-function consult--project-root "consult")
(declare-function my/buffer-projectless-p "init" (buffer))

(use-package consult
  :bind (("C-x b"   . consult-buffer)
         ("C-x p b" . consult-project-buffer)
         ("M-y"     . consult-yank-pop)
         ("M-g g"   . consult-goto-line)
         ("M-g i"   . consult-imenu)
         ("M-g o"   . consult-outline)
         ("M-g f"   . consult-flymake)
         ("M-s l"   . consult-line)
         ("M-s L"   . consult-line-multi)
         ("M-s r"   . consult-ripgrep)
         ("M-s f"   . consult-fd)
         ("C-x C-r" . consult-recent-file)
         ;; In isearch, M-e edits the search through its history, and M-s l
         ;; passes the search string to consult-line.
         :map isearch-mode-map
         ("M-e"   . consult-isearch-history)
         ("M-s l" . consult-line)
         ("M-s L" . consult-line-multi))
  :custom
  ;; < narrows the candidates to one group: b for buffers, f for files.
  (consult-narrow-key "<")
  ;; C-x b lists the buffers of the current project, then the buffers of no
  ;; project: the scratch buffer, Gnus, a shell in the home directory. Another
  ;; project's buffers need the narrow key `a', so the way to them is
  ;; C-x p p. C-x p k closes a project once the work in it is done.
  (consult-buffer-sources
   '(my/consult-source-project-buffer
     my/consult-source-global-buffer
     my/consult-source-any-buffer
     consult-source-hidden-buffer
     consult-source-modified-buffer
     consult-source-recent-file
     consult-source-buffer-register
     consult-source-file-register
     consult-source-bookmark
     consult-source-project-recent-file-hidden
     consult-source-project-root-hidden))
  :config
  ;; Two of these sources copy a stock plist, so consult must load first.
  ;; `plist-get' reads the first value of a key, so a prepended key overrides.
  (defun my/buffer-projectless-p (buffer)
    "Return non-nil when BUFFER belongs to no project.
A remote directory counts as project-less: `project-current' would open
a connection to answer."
    (let ((dir (buffer-local-value 'default-directory buffer)))
      (or (file-remote-p dir) (not (project-current nil dir)))))

  ;; `:enabled' drops this source outside a project, which gives `:default',
  ;; the buffer RET takes on empty input, to the source after it.
  (defvar my/consult-source-project-buffer
    `( :default t
       :enabled ,(lambda () (and consult-project-function (consult--project-root)))
       ,@consult-source-project-buffer)
    "The buffers of the current project, and the default source inside one.")

  (defvar my/consult-source-global-buffer
    `( :name     "Buffer"
       :narrow   ?g
       :category buffer
       :face     consult-buffer
       :history  buffer-name-history
       :state    ,#'consult--buffer-state
       :default  t
       :items
       ,(lambda ()
          (consult--buffer-query
           :sort 'visibility
           ;; Outside a project no filter applies, so the list is every buffer.
           :predicate (and (consult--project-root) #'my/buffer-projectless-p)
           :as #'consult--buffer-pair)))
    "The buffers of no project, or every buffer when point is in no project.")

  (defvar my/consult-source-any-buffer
    `( :hidden t :name "Any Buffer" :narrow ?a ,@consult-source-buffer)
    "Every buffer, whichever project it belongs to."))

;; Marginalia puts an annotation beside every candidate: a docstring for a
;; command, the size and date of a file.
(use-package marginalia
  :init (marginalia-mode 1))

;; Act on the candidate or the thing at point. C-h after a prefix key lists the
;; commands under it in the minibuffer, where you can filter them.
(use-package embark
  :bind (("C-."   . embark-act)
         ("C-;"   . embark-dwim)
         ("C-h B" . embark-bindings))
  ;; This is a core option, so :init sets it at startup, not when embark
  ;; loads. The command is autoloaded, and the first C-h after a prefix loads
  ;; embark.
  :init
  (setopt prefix-help-command #'embark-prefix-help-command))

;; A prefix key, and a one-second pause, lists the commands under it in a window
;; at the bottom.
(use-package which-key
  :custom
  (which-key-idle-delay 1.0)
  ;; This is off, so which-key leaves prefix-help-command to embark.
  (which-key-use-C-h-commands nil)
  :init (which-key-mode 1))

(use-package embark-consult
  :hook (embark-collect-mode . consult-preview-at-point-mode))

;; To jump to a visible position, press M-j, then type the characters you see
;; there. In isearch, M-j jumps to one of the matches. After M-j, `.' on a
;; target runs Embark there and leaves point where it is. C-M-j keeps
;; default-indent-new-line.
(defvar avy-ring)
(declare-function embark-act "embark")
(declare-function ring-ref "ring")

(defun my/avy-action-embark (pt)
  "Run `embark-act' at PT, then return to the window avy started from."
  (unwind-protect
      (save-excursion
        (goto-char pt)
        (embark-act))
    (select-window (cdr (ring-ref avy-ring 0))))
  t)

(use-package avy
  :bind (("M-j"   . avy-goto-char-timer)
         ("M-g l" . avy-goto-line)
         :map isearch-mode-map
         ("M-j" . avy-isearch))
  :config (setf (alist-get ?. avy-dispatch-alist) #'my/avy-action-embark))

;;;; Completion at point: Corfu + Cape

;; Corfu draws a child frame at point. A tty draws child frames from Emacs 31,
;; so on 30 a terminal frame keeps the built-in completion-at-point in the
;; minibuffer.
;; Elsewhere, grey text at point shows the first completion, and TAB accepts
;; it. Where Corfu draws, the popup already shows that candidate.
(defun my/corfu-maybe ()
  "Turn on `corfu-mode' where this frame can draw a child frame.
Elsewhere, turn on `completion-preview-mode'."
  (if (or (display-graphic-p) (>= emacs-major-version 31))
      (corfu-mode 1)
    (completion-preview-mode 1)))
(use-package corfu
  :hook ((prog-mode text-mode) . my/corfu-maybe)
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0.15)
  (corfu-auto-prefix 2)
  (corfu-cycle t))

;; The docstring of the selected candidate shows beside the popup.
(use-package corfu-popupinfo
  :after corfu
  :hook (corfu-mode . corfu-popupinfo-mode)
  :custom (corfu-popupinfo-delay '(0.25 . 0.1)))

;; Cape adds completion sources: words in open buffers, and file paths.
(use-package cape
  :init
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  (add-hook 'completion-at-point-functions #'cape-file))

;;;; Search on rg

;; xref and M-x grep run grep by default. install.sh puts rg on every machine,
;; so they run rg here. You pick a definition or a reference in the minibuffer,
;; with a preview. consult-xref is autoloaded, so this holds before consult
;; loads.
(setopt xref-search-program 'ripgrep
        xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)
;; grep appends /dev/null to a command so that grep names the file of a match,
;; and rg would search that path too. -H names the file instead. This uses
;; setq, not :custom. grep-command is an autoloaded option, so a Custom set
;; loads grep and compile at startup to check the type. grep keeps these when
;; it loads.
(defvar grep-use-null-device)
(setq grep-command "rg -nS -H --no-heading "
      grep-use-null-device nil)

;;;; Tree-sitter

(require 'treesit)
;; Emacs 31 pins every grammar here to the commit its mode is tested with, and
;; each mode file registers its pin. An entry in this list would come first and
;; override the pin, so the list is for Emacs 30, whose modes register none.
(when (< emacs-major-version 31)
  (setopt treesit-language-source-alist
          '((bash "https://github.com/tree-sitter/tree-sitter-bash")
            (c "https://github.com/tree-sitter/tree-sitter-c")
            (cpp "https://github.com/tree-sitter/tree-sitter-cpp")
            (go "https://github.com/tree-sitter/tree-sitter-go")
            (gomod "https://github.com/camdencheek/tree-sitter-go-mod")
            (java "https://github.com/tree-sitter/tree-sitter-java")
            (json "https://github.com/tree-sitter/tree-sitter-json")
            (python "https://github.com/tree-sitter/tree-sitter-python")
            (toml "https://github.com/tree-sitter/tree-sitter-toml")
            (yaml "https://github.com/ikatyang/tree-sitter-yaml"))))

;; Each classic mode that has a tree-sitter counterpart remaps to it.
(setopt major-mode-remap-alist
        '((sh-mode . bash-ts-mode)
          (c-mode . c-ts-mode)
          (c++-mode . c++-ts-mode)
          (c-or-c++-mode . c-or-c++-ts-mode)
          (java-mode . java-ts-mode)
          (js-json-mode . json-ts-mode)
          (python-mode . python-ts-mode)
          (conf-toml-mode . toml-ts-mode)))

;; Go and YAML have no classic mode in Emacs. Their ts-modes register a file
;; association only when the grammar is already installed, so a new machine
;; would open .go in fundamental-mode. This registers the associations.
;; `my/treesit-install-missing' then fetches the grammar on the first file.
(dolist (entry '(("\\.go\\'" . go-ts-mode)
                 ("/go\\.mod\\'" . go-mod-ts-mode)
                 ("\\.ya?ml\\'" . yaml-ts-mode)))
  (add-to-list 'auto-mode-alist entry))

;; The mode name does not always match the grammar name: c++-ts-mode uses
;; cpp, and go-mod-ts-mode uses gomod. So the pairs are explicit, not derived
;; from the mode name.
(defconst my/treesit-mode-languages
  '((bash-ts-mode . bash) (c-ts-mode . c) (c++-ts-mode . cpp)
    (go-ts-mode . go) (go-mod-ts-mode . gomod) (java-ts-mode . java)
    (json-ts-mode . json) (python-ts-mode . python) (toml-ts-mode . toml)
    (yaml-ts-mode . yaml))
  "The grammar language of each tree-sitter mode this config uses.")

;; A missing grammar installs itself on the first file of its kind, so a new
;; machine needs no manual step. Emacs 31 does this through
;; `treesit-auto-install-grammar'. On 30, `my/treesit-install-missing' does it.
(defun my/treesit-install-missing ()
  "Install the grammar of the current tree-sitter mode when it is absent.
Then enter the mode again with the grammar in place."
  (let ((lang (alist-get major-mode my/treesit-mode-languages)))
    (when (and lang (not (treesit-language-available-p lang)))
      (message "Installing the %s grammar..." lang)
      (treesit-install-language-grammar lang)
      (when (treesit-language-available-p lang)
        (funcall major-mode)))))

(if (boundp 'treesit-auto-install-grammar)
    (setopt treesit-auto-install-grammar 'always)
  (dolist (pair my/treesit-mode-languages)
    (add-hook (intern (format "%s-hook" (car pair))) #'my/treesit-install-missing)))

;;;; eglot

(use-package eglot
  :hook ((c-ts-mode c++-ts-mode python-ts-mode go-ts-mode java-ts-mode) . eglot-ensure)
  :custom
  ;; eglot manages a file that xref opens outside the project, such as a
  ;; header under /usr/include.
  (eglot-extend-to-xref t)
  ;; eglot keeps no events log. Set :size to a number to debug a server.
  (eglot-events-buffer-config '(:size 0))
  :config
  ;; This entry is first in the list, so eglot picks basedpyright over the
  ;; other Python servers that its own table names.
  (add-to-list 'eglot-server-programs
               '((python-mode python-ts-mode) . ("basedpyright-langserver" "--stdio"))))

;;;; Diagnostics

;; A diagnostic shows at the end of its line, M-n and M-p go through the
;; diagnostics, and M-g f lists them. The end-of-line option takes t on Emacs
;; 30 and 31 both.
(use-package flymake
  :bind (:map flymake-mode-map
              ("M-n" . flymake-goto-next-error)
              ("M-p" . flymake-goto-prev-error))
  :custom (flymake-show-diagnostics-at-end-of-line t))

;;;; Format on save through the language server

;; gopls, jdtls, and clangd implement textDocument/formatting. So any buffer
;; whose server reports the capability formats before a save. Go also gets its
;; imports organised first, which is what goimports does. Python formats with
;; ruff, in the section Python formatter: ruff. jdtls needs no profile. eglot
;; sends tab-width and indent-tabs-mode as the formatting options, so Java gets
;; 4 spaces from `tab-width'. A project that needs a style supplies its own
;; java.format.settings.url.
(declare-function eglot-managed-p "eglot")
(declare-function eglot-server-capable "eglot")
(declare-function eglot-format-buffer "eglot")
(declare-function eglot-code-action-organize-imports "eglot")

;; A directory-local nil turns the save hooks off, for a shared repository
;; whose diffs must stay small. lisp/site.el sets it per directory, and C-c f
;; formats on demand either way.
(defvar-local my/format-on-save t
  "Whether a save formats this buffer through eglot or ruff.")
(put 'my/format-on-save 'safe-local-variable #'booleanp)

(defun my/eglot-format-buffer ()
  "Organise the imports where the server does that, then format the buffer."
  (when (derived-mode-p 'go-ts-mode)
    (ignore-errors (eglot-code-action-organize-imports (point-min) (point-max))))
  (eglot-format-buffer))

(defun my/eglot-format-before-save ()
  "Format the buffer through eglot when `my/format-on-save' is on."
  (when my/format-on-save (my/eglot-format-buffer)))

(defun my/eglot-format-on-save ()
  "Add or remove the save hook as eglot starts or stops managing this buffer."
  (if (and (eglot-managed-p) (eglot-server-capable :documentFormattingProvider))
      (add-hook 'before-save-hook #'my/eglot-format-before-save nil t)
    (remove-hook 'before-save-hook #'my/eglot-format-before-save t)))
(add-hook 'eglot-managed-mode-hook #'my/eglot-format-on-save)

;;;; Python formatter: ruff

;; basedpyright checks types and completes, and formats nothing: pyright does
;; not implement textDocument/formatting. ruff is the formatter, and
;; setup-python.sh installs it as a uv tool. So a save runs ruff: first the
;; import sorter (rule set I, the isort rules), then the formatter. That is the
;; order that ruff itself documents. The replace keeps point and marks in
;; place.
;; ruff runs on the host of the file, so a remote file formats with the
;; pyproject.toml beside it. `process-file' goes to that host, and takes its
;; input from a file there, not from the buffer.
(defun my/ruff--pipe (args)
  "Pipe the buffer through ruff with ARGS. Return the output buffer, or nil."
  (let ((in (make-nearby-temp-file "ruff"))
        (out (generate-new-buffer " *ruff*")))
    (unwind-protect
        (progn
          (write-region (point-min) (point-max) in nil 'silent)
          ;; This takes stdout only: a warning on stderr would go into the
          ;; formatted text.
          (if (zerop (apply #'process-file "ruff" in (list out nil) nil args))
              out
            (kill-buffer out)
            nil))
      (delete-file in))))

(defun my/ruff-format-buffer ()
  "Sort the imports and format the buffer with ruff, when ruff is on PATH."
  (when (executable-find "ruff" t)
    (let ((file (file-local-name (or (buffer-file-name) "stdin.py"))))
      (dolist (args `(("check" "--fix" "--select" "I" "--quiet" "--stdin-filename" ,file "-")
                      ("format" "--stdin-filename" ,file "-")))
        (let ((out (my/ruff--pipe args)))
          (when out
            (if (>= emacs-major-version 31)
                (replace-region-contents (point-min) (point-max) out)
              (with-no-warnings (replace-buffer-contents out)))
            (kill-buffer out)))))))

(defun my/ruff-format-before-save ()
  "Format the buffer with ruff when `my/format-on-save' is on."
  (when my/format-on-save (my/ruff-format-buffer)))

(defun my/ruff-format-on-save ()
  "Format with ruff before each save of this buffer."
  (add-hook 'before-save-hook #'my/ruff-format-before-save nil t))
(add-hook 'python-ts-mode-hook #'my/ruff-format-on-save)
(add-hook 'python-mode-hook #'my/ruff-format-on-save)

;; C-c f formats the buffer on demand: through eglot where the server formats,
;; through ruff in a Python buffer.
(defun my/format-buffer ()
  "Format this buffer through eglot or ruff."
  (interactive)
  (cond ((and (featurep 'eglot) (eglot-managed-p)
              (eglot-server-capable :documentFormattingProvider))
         (my/eglot-format-buffer))
        ((derived-mode-p 'python-mode 'python-ts-mode)
         (my/ruff-format-buffer))
        (t (message "No formatter for %s" major-mode))))
(keymap-global-set "C-c f" #'my/format-buffer)

;;;; Debugger: Dape

;; Dape is a DAP client. It shows breakpoints in the margin, and locals and a
;; REPL in side windows. gud's M-x gdb and M-x lldb stay as the text-only
;; alternative. The adapters are gdb's own `-i dap' on Linux (gdb 14 or newer,
;; which setup-c.sh installs), and lldb-dap. Xcode installs lldb-dap outside
;; PATH on macOS, hence xcrun.
;; The keys are on C-c because gud.el runs
;; (global-set-key gud-key-prefix gud-global-map) when it loads, and its prefix
;; is C-x C-a. A binding there disappears with the first M-x gdb.
(declare-function dape-ensure-command "dape")
(use-package dape
  :commands (dape dape-breakpoint-toggle)
  :bind (("C-c d" . dape)
         ("C-c b" . dape-breakpoint-toggle))
  :custom
  (dape-buffer-window-arrangement 'right)
  (dape-inlay-hints t)
  :config
  (when (and (eq system-type 'darwin) (not (executable-find "lldb-dap")))
    (let ((cfg (alist-get 'lldb-dap dape-configs)))
      (plist-put cfg 'command "xcrun")
      (plist-put cfg 'command-args '("lldb-dap"))))
  ;; debugpy is a uv tool in its own venv, so `python -m debugpy.adapter', the
  ;; default, finds no module. The tool installs debugpy-adapter on PATH: run it.
  (when (executable-find "debugpy-adapter")
    (let ((cfg (alist-get 'debugpy dape-configs)))
      (plist-put cfg 'command "debugpy-adapter")
      ;; The default check runs COMMAND -c "import debugpy.adapter", which
      ;; debugpy-adapter rejects. Check that the command exists instead.
      (plist-put cfg 'ensure #'dape-ensure-command)
      ;; The bind is loopback only: the adapter evaluates arbitrary expressions
      ;; in the debuggee, so a wildcard bind gives that to the whole network.
      (plist-put cfg 'command-args '("--host" "127.0.0.1" "--port" :autoport)))))

;;;; Common Lisp

;; Sly loads Slynk through the Quicklisp that setup-sbcl.sh installs. :commands
;; defers it: nothing loads until the first M-x sly.
(use-package sly
  :commands (sly sly-connect)
  :custom (inferior-lisp-program "sbcl"))

;; paredit edits Lisp by structure: a delimiter always has its pair, and the
;; sexp commands slurp, barf, and raise. M-s stays the search prefix, and C-c s
;; splices. paredit inserts its own pairs, so electric-pair is off in these
;; buffers.
(defvar paredit-mode-map)
(declare-function paredit-splice-sexp "paredit")

;; paredit stays off in *scratch* and the Sly REPL. It binds RET and C-j, which
;; there send the input and evaluate the sexp. *scratch* is
;; lisp-interaction-mode, which derives from emacs-lisp-mode and so runs its
;; hook too.
(defun my/paredit-maybe ()
  "Turn on `paredit-mode', except in `lisp-interaction-mode'."
  (unless (derived-mode-p 'lisp-interaction-mode)
    (paredit-mode 1)))
(defun my/paredit-no-electric-pair ()
  "Turn `electric-pair-local-mode' off, because paredit pairs the delimiters."
  (electric-pair-local-mode -1))
(use-package paredit
  ;; This applies only once paredit is installed. package.el opens paredit's
  ;; own files in emacs-lisp-mode while it generates their autoloads. The mode
  ;; hook would then call a paredit that is not loadable yet.
  :if (locate-library "paredit")
  :hook (((lisp-mode emacs-lisp-mode) . my/paredit-maybe)
         (paredit-mode . my/paredit-no-electric-pair))
  :config
  (keymap-unset paredit-mode-map "M-s" t)
  ;; M-? stays xref-find-references, and C-<left> and C-<right> stay windmove.
  ;; C-) and C-} remain the slurp and barf keys.
  (dolist (key '("M-?" "C-<left>" "C-<right>"))
    (keymap-unset paredit-mode-map key t))
  (keymap-set paredit-mode-map "C-c s" #'paredit-splice-sexp))

;;;; Magit

;; C-x t g in tmux opens magit in a popup, in a frame made for that one job.
;; The tools menu calls `my/magit-popup', which marks the frame. `q' deletes
;; a marked frame, and does not leave it on *scratch*. A magit buffer reached
;; any other way buries, because no other frame has the mark.
(defun my/magit-popup ()
  "Open `magit-status' in a frame that `q' may close."
  (interactive)
  (set-frame-parameter nil 'my-magit-popup t)
  (magit-status))

(declare-function magit-mode-quit-window "magit-mode")
(defun my/magit-bury-buffer (kill-buffer)
  "Close the tmux popup frame, or bury the buffer as magit normally does."
  (if (frame-parameter nil 'my-magit-popup)
      (delete-frame)
    (magit-mode-quit-window kill-buffer)))

(defvar magit-tramp-pipe-stty-settings)
(use-package magit
  :bind ("C-x g" . magit-status)
  :custom (magit-bury-buffer-function #'my/magit-bury-buffer)
  ;; Over TRAMP's direct processes, a hunk stage blocks on a pipe, not on a pty.
  :config (setq magit-tramp-pipe-stty-settings 'pty))

;; Bars beside the buffer mark the lines that differ from git, and magit
;; refreshes them when it refreshes itself. The marks go in the margin, which a
;; terminal frame has, rather than the fringe, which it has not.
;; The package loads one idle second after startup, because the modes load vc,
;; log-view, and diff-mode. A buffer that is already open gets its margin then.
(use-package diff-hl
  :defer 1
  :hook (magit-post-refresh . diff-hl-magit-post-refresh)
  :config
  (global-diff-hl-mode 1)
  (diff-hl-margin-mode 1))

;;;; Shells

;; In a tty frame, tmux is the terminal: M-n splits and M-f opens a popup
;; shell. A GUI frame (ce, alt+shift+o, VISUAL) has no tmux, so the shells are
;; here.
;; eshell is the Lisp shell, on C-x p e. Its full-screen commands run in eat,
;; not in term.el.
;; em-term holds the list, and loads with the first eshell.
(use-package em-term
  :defer t
  :config
  ;; The TUI programs that this repository uses extend eshell's own list.
  (dolist (cmd '("btop" "k9s" "lazydocker" "claude"))
    (add-to-list 'eshell-visual-commands cmd)))

;; eat runs a real bash, so the fzf keys and the .aliases functions work, which
;; eshell cannot offer. It is pure Elisp, from NonGNU ELPA: no native code can
;; crash the daemon. .bashrc sources the shell integration for directory
;; tracking.
(use-package eat
  :hook (eshell-load . eat-eshell-visual-command-mode)
  :bind (("C-c t" . eat)
         :map project-prefix-map
         ("s" . eat-project))
  :custom
  ;; C-d closes the buffer, as it closes a tmux popup.
  (eat-kill-buffer-on-exit t)
  :config
  (add-to-list 'project-switch-commands '(eat-project "Shell") t))

;;;; Org

;; Notes are in $ORG_DIR, outside the Obsidian vault, which stays markdown
;; because Obsidian and the vault commands read it. Babel runs a block on
;; C-c C-c and asks once per block. A notebook shares one interpreter across
;; its blocks with `#+PROPERTY: header-args :session nb :results output'.
(use-package org
  :bind (("C-c a" . org-agenda)
         ("C-c c" . org-capture)
         ("C-c l" . org-store-link))
  :custom
  (org-directory (file-name-as-directory (or (getenv "ORG_DIR") "~/org")))
  (org-agenda-files (list org-directory))
  (org-default-notes-file (expand-file-name "inbox.org" org-directory))
  (org-startup-indented t)
  (org-hide-emphasis-markers t)
  (org-return-follows-link t)
  (org-src-window-setup 'current-window)
  (org-src-preserve-indentation t)
  (org-edit-src-content-indentation 0)
  (org-confirm-babel-evaluate t)
  ;; This is the python3 on PATH. A notebook that needs packages sets, per file,
  ;; #+PROPERTY: header-args:python :python "uv run --project DIR python"
  (org-babel-python-command "python3")
  ;; ob-lisp defaults to SLIME; the REPL here is Sly.
  (org-babel-lisp-eval-fn #'sly-eval)
  :config
  (make-directory org-directory t)
  (require 'org-tempo)                  ; <s TAB expands to a src block
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t) (shell . t) (python . t) (C . t) (lisp . t) (sqlite . t))))

;; A :session is an interpreter in a comint buffer, and Org never stops it.
;; The advice records each buffer that a Python or shell session start
;; returns. So the kill takes those buffers, and leaves your own M-x shell and
;; run-python alone. The kill leaves Sly alone too: it is your own REPL, and
;; Babel only uses it.
(defvar my/org-babel-session-buffers nil
  "The buffers that Babel started, or took, as a :session interpreter.")

(defun my/org-babel-record-session (session)
  "Record the buffer of SESSION, a session start's return value, and return it."
  (when-let* ((buf (and session (get-buffer session))))
    (add-to-list 'my/org-babel-session-buffers buf))
  session)

(with-eval-after-load 'ob-python
  (advice-add 'org-babel-python-initiate-session :filter-return
              #'my/org-babel-record-session))
(with-eval-after-load 'ob-shell
  (advice-add 'org-babel-sh-initiate-session :filter-return
              #'my/org-babel-record-session))

(defun my/org-babel-kill-sessions ()
  "Kill every Babel session interpreter and its buffer."
  (interactive)
  (dolist (buf my/org-babel-session-buffers)
    (when (buffer-live-p buf)
      (let ((kill-buffer-query-functions nil))
        (kill-buffer buf))))
  (setq my/org-babel-session-buffers nil))

(defun my/org-kill-sessions-when-last ()
  "Kill the Babel sessions when the last Org buffer closes."
  (when (and (derived-mode-p 'org-mode)
             (not (seq-some (lambda (b)
                              (and (not (eq b (current-buffer)))
                                   (eq (buffer-local-value 'major-mode b) 'org-mode)))
                            (buffer-list))))
    (my/org-babel-kill-sessions)))
(add-hook 'kill-buffer-hook #'my/org-kill-sessions-when-last)

;;;; Markdown

;; This mode is for the Obsidian vault and every README. text-mode-hook gives
;; the buffer its proportional face and its wrapping.
(use-package markdown-mode
  :defer t)

;;;; Web and feeds

;; EWW renders a page as text, which is what an article is, so it takes every
;; link Emacs opens. C-c w opens a URL, and offers the one at point. In the
;; page, R renders it readable, & sends it to the system browser, and a
;; bookmark returns to it.
(use-package eww
  :bind ("C-c w" . eww)
  ;; The title names the buffer, so several pages stay apart.
  :custom (eww-auto-rename-buffer 'title))

(use-package shr
  :defer t
  :custom
  ;; The page takes the colours of the theme, which Modus holds at AAA
  ;; contrast, rather than the ones its author chose.
  (shr-use-colors nil)
  (shr-max-image-proportion 0.6))

;; Four kinds of page need a JavaScript engine or a session, and EWW has
;; neither, so they go straight to the system browser. A page reached any
;; other way opens in EWW, and & sends it on from there. A host that is
;; specific to one machine belongs in lisp/site.el.
(setopt browse-url-browser-function #'eww-browse-url
        browse-url-secondary-browser-function #'browse-url-default-browser
        browse-url-handlers
        '(("\\`https?://\\(www\\.\\)?youtu\\(be\\.com\\|\\.be\\)/" . browse-url-default-browser)
          ("\\`https?://[a-z]+\\.google\\.com/" . browse-url-default-browser)
          ("\\`https?://\\([^/]*\\.\\)?github\\.com/" . browse-url-default-browser)
          ("\\`https?://\\(localhost\\|127\\.0\\.0\\.1\\)[:/]" . browse-url-default-browser)))

;; elfeed is an RSS reader, on C-c e. elfeed.org holds the feeds, so every
;; machine reads the same list. The database is generated state, and stays on
;; the machine that read it.
(use-package elfeed
  :bind ("C-c e" . elfeed)
  :custom
  (elfeed-db-directory (expand-file-name "elfeed/" my/state-dir))
  (elfeed-search-filter "@2-weeks-ago +unread"))

;; A headline of elfeed.org that starts with http is a feed, and it takes the
;; tags of its ancestors. The default file is the one install.sh links.
(use-package elfeed-org
  :after elfeed
  :config (elfeed-org))

;;;; Mail

;; Gnus reads the mailbox over IMAP, and the public list archives over NNTP.
;; The null backend is the primary method, so every server is an equal entry in
;; the secondary list. A second provider is a second entry. The password comes
;; from authinfo.gpg, which gpg decrypts through the YubiKey, so no login
;; appears here. `gnus-posting-styles' is where a From address per account goes.

(defconst my/mail-dir (expand-file-name "mail/" my/state-dir)
  "Where Gnus keeps what it generates: group state, caches and drafts.")

;; This sets the servers through `setq', not `setopt'. The type of
;; `gnus-select-method' is in gnus.el, so a `setopt' loads the whole of Gnus
;; at startup to check the value against it.
(setq gnus-select-method '(nnnil "")
      gnus-secondary-select-methods
      '((nnimap "gmail"
                (nnimap-address "imap.gmail.com")
                (nnimap-server-port 993)
                (nnimap-stream ssl))
        ;; These are public archives, and need no account. lore holds the
        ;; kernel lists and the lists related to them, and gmane holds the GNU
        ;; and Emacs ones. `A A' in the group buffer lists what a server holds,
        ;; and `u' subscribes to a group.
        (nntp "lore" (nntp-address "nntp.lore.kernel.org"))
        (nntp "gmane" (nntp-address "news.gmane.io"))))

;; The address is the one that Gmail sends as. Gmail rewrites an alias that it
;; does not recognise. With its defaults, Gnus fills ~/News and ~/Mail, writes
;; ~/.newsrc, and puts an autosaved draft in the home directory.
;; This uses setq, not setopt: to check the type, setopt loads sendmail at
;; startup. Gnus sends with message, and message follows send-mail-function
;; when it loads.
(setq send-mail-function #'smtpmail-send-it)
(setopt user-full-name "Ishmael Aqsar"
        user-mail-address "ishmael-dev@aqsar.dev"
        ;; The list is one file, and the file is encrypted. Emacs never reads
        ;; a plaintext ~/.authinfo, and the credentials stay out of the home
        ;; directory.
        auth-sources (list (locate-user-emacs-file "authinfo.gpg"))
        smtpmail-smtp-server "smtp.gmail.com"
        smtpmail-smtp-service 587
        smtpmail-stream-type 'starttls
        ;; A server that holds thousands of lists answers slowly. You look for
        ;; a list yourself, so Gnus has no need to report new lists at every
        ;; start.
        gnus-check-new-newsgroups nil
        ;; Gnus alone reads the .newsrc.eld beside it, so the legacy .newsrc
        ;; takes a write and gives no benefit.
        gnus-save-newsrc-file nil
        gnus-read-newsrc-file nil
        gnus-home-directory my/mail-dir
        gnus-directory my/mail-dir
        gnus-startup-file (expand-file-name "newsrc" my/mail-dir)
        gnus-init-file (expand-file-name "gnus.el" my/mail-dir)
        gnus-cache-directory (expand-file-name "cache/" my/mail-dir)
        gnus-article-save-directory (expand-file-name "saved/" my/mail-dir)
        gnus-kill-files-directory (expand-file-name "score/" my/mail-dir)
        gnus-agent-directory (expand-file-name "agent/" my/mail-dir)
        message-directory my/mail-dir
        mail-source-directory my/mail-dir
        message-auto-save-directory (expand-file-name "drafts/" my/mail-dir)
        nndraft-directory (expand-file-name "drafts/" my/mail-dir)
        smtpmail-queue-dir (expand-file-name "queue/" my/mail-dir)
        nnmail-message-id-cache-file (expand-file-name "message-id-cache" my/mail-dir))

(use-package gnus
  :bind ("C-c m" . gnus))

;;;; KDB

;; q-mode edits .q files and runs a q shell in comint. Its flymake backend
;; evaluates the file in a local q, so a query file would flag every remote
;; table as unknown. So flymake stays off in .q buffers, and nothing here turns
;; it on.
(use-package q-mode
  :defer t)

;; kdb.el, in lisp/, runs q buffers against a remote kdb server from
;; `kdb-targets'. A local q holds the handle. Results print at a wide console
;; and open in a grid, and completion offers the server's tables and columns.
;; The targets are site data: lisp/kdb-site.el sets them where it exists.
(use-package kdb
  :load-path "lisp"
  :hook (q-mode . kdb-mode)
  :bind-keymap ("C-c k" . kdb-map)
  :config (require 'kdb-site nil t))

;;;; Site

;; ~/.config/emacs/lisp/site.el holds what is specific to one machine, like
;; kdb-site.el. It holds the directory classes of shared repositories, whose
;; diffs must stay small, and a browse-url handler for an internal host. The
;; public repository has neither file. For example:
;;   (dir-locals-set-class-variables 'shared '((nil . ((my/format-on-save . nil)))))
;;   (dir-locals-set-directory-class "~/work/shared-repo/" 'shared)
(load (locate-user-emacs-file "lisp/site.el") 'noerror 'nomessage)

;;;; Server

;; A daemon starts its server after the init, and a second start here would
;; restart it.
(require 'server)
(unless (or noninteractive (daemonp) (server-running-p))
  (server-start))

;;; init.el ends here
