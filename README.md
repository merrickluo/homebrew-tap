# homebrew-tap

> **Disclaimer:** `emacs-gpui` is created with an AI assistant as a personal
> experiment and is not an official GNU Emacs release or a supported project.

Homebrew tap for [`merrickluo/emacs`](https://github.com/merrickluo/emacs) (`feature/gpui`).

## Install (macOS)

```sh
brew install --HEAD merrickluo/tap/emacs-gpui
```

To build without native compilation:

```sh
brew install --HEAD --without-native-comp merrickluo/tap/emacs-gpui
```

## Upgrade

```sh
brew upgrade --fetch-HEAD emacs-gpui
```

## Uninstall

```sh
brew uninstall emacs-gpui
brew untap merrickluo/tap
```

## `Emacs.app`

An `Emacs.app` wrapper bundle is installed under `$(brew --prefix)/opt/emacs-gpui/Emacs.app`.
To add it to `/Applications` for Spotlight and Launchpad, create a Finder alias:

```sh
osascript -e "tell application \"Finder\" to make alias file to POSIX file \"$(brew --prefix)/opt/emacs-gpui/Emacs.app\" at POSIX file \"/Applications\""
```

Or create a symlink (Launchpad/Dock works, though Spotlight may not index symlinks):

```sh
ln -s "$(brew --prefix)/opt/emacs-gpui/Emacs.app" /Applications/Emacs.app
```
