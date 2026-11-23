;;; early-init.el --- Runs before the package system and the first frame  -*- lexical-binding: t; -*-

;;; Commentary:

;; This file does two jobs. The first keeps the native-compilation cache out
;; of ~/.config/emacs/, with the other generated files. The redirect has to
;; happen here, because Emacs picks the cache directory before init.el loads.
;; The second takes the repeated work out of startup: garbage collection,
;; file-name handlers, and frame resizes. Each one takes time and gives no
;; benefit while the init runs.

;;; Code:

(when (fboundp 'startup-redirect-eln-cache)
  (startup-redirect-eln-cache
   (expand-file-name "emacs/eln-cache/"
                     (or (getenv "XDG_STATE_HOME") "~/.local/state/"))))

;; One autoload file serves every package, instead of one file per package.
;; Each install refreshes it: M-x package-install does, and so does
;; setup-emacs.sh.
;; Emacs generates the file, so it goes with the other generated files.
;; This uses setq, not setopt. setopt checks the type of an option. To find
;; the type of these two, it loads package.el, which the quickstart file
;; exists to skip.
(setq package-quickstart t
      package-quickstart-file
      (expand-file-name "emacs/package-quickstart.el"
                        (or (getenv "XDG_STATE_HOME") "~/.local/state/")))

;; No garbage collection runs during startup. The startup hook restores a
;; threshold that keeps pauses short in an editing session.
(setq gc-cons-threshold most-positive-fixnum)
(defvar my/file-name-handler-alist file-name-handler-alist
  "The handlers to restore after startup. Every `load' searches this list.")
(setq file-name-handler-alist nil)
(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold (* 16 1024 1024)
                  gc-cons-percentage 0.1
                  file-name-handler-alist my/file-name-handler-alist)))

;; The init changes faces and bars, and each change would resize the frame.
;; A frame resizes by the pixel, not by the character cell.
(setopt frame-inhibit-implied-resize t
        frame-resize-pixelwise t)
(push '(vertical-scroll-bars) default-frame-alist)
(push '(tool-bar-lines . 0) default-frame-alist)
;; The title bar is light, to match modus-operandi-tinted. A tty frame ignores
;; ns parameters.
(when (eq system-type 'darwin)
  (push '(ns-appearance . light) default-frame-alist)
  (push '(ns-transparent-titlebar . t) default-frame-alist))

;;; early-init.el ends here
