# Native Lisp Android App (Termux)

This is a native Android application written in **Common Lisp (SBCL)**. 
It runs inside the Termux environment and renders a native Android UI using the `Termux:GUI` API.

## Architecture

Because Common Lisp (SBCL) has specific constraints regarding Linux Abstract Namespace Sockets on Android, this project uses a "Hybrid Bridge" architecture:

1.  **The Brain (`app.lisp`):** Written in Common Lisp. Handles all application logic, UI layout definitions, and event handling.
2.  **The Driver (`bridge.py`):** Written in Python. Acts as a network adapter. It creates the specific Unix Abstract Sockets required by the Termux:GUI protocol and pipes data to/from Lisp via Standard I/O.
3.  **The UI (Termux:GUI):** A native Android app that receives JSON commands and renders native widgets (TextViews, Buttons, etc.).

## Prerequisites

On your Android device, you need:
1.  **Termux** (From F-Droid)
2.  **Termux:GUI** (App from F-Droid + Package via `pkg install termux-gui`)
3.  **SBCL:** `pkg install sbcl`
4.  **Python:** `pkg install python`
5.  **Quicklisp:** Installed in your Lisp environment.

## Dependencies

The Lisp code requires the following Quicklisp libraries:
* `cl-json`
* `uiop`

## How to Run

Simply execute the Lisp script using SBCL in script mode:

```bash
sbcl --script app.lisp
