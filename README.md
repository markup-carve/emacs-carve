# carve-mode

[![CI](https://img.shields.io/github/actions/workflow/status/markup-carve/emacs-carve/ci.yml?branch=main&label=CI)](https://github.com/markup-carve/emacs-carve/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/markup-carve/emacs-carve)](https://github.com/markup-carve/emacs-carve/releases/latest)
[![License](https://img.shields.io/github/license/markup-carve/emacs-carve)](LICENSE)

An Emacs major mode for Carve `.crv` files. Version 0.2.0 requires Emacs 27.1 or later. The `main` branch follows Carve 0.2. See the [Carve documentation](https://markup-carve.github.io/carve/) for the markup language.

## Features

- Syntax highlighting and heading navigation.
- Optional CLI preview and `carve-lsp` support.

## Install

Add this repository to `load-path`:

```elisp
(add-to-list 'load-path "/path/to/emacs-carve")
(require 'carve-mode)
```

## Usage

Open a `.crv` file to enter `carve-mode`.

## Documentation

- [Carve documentation](https://markup-carve.github.io/carve/)
- [Setup and full guide](docs/guide.md)
- [Documentation index](docs/README.md)
