# Security Policy

Runtime Radar is a local runtime inspection tool. It should stay read-only unless
a future feature clearly asks the user before changing process state.

## Reporting

Please open a private security advisory on GitHub if the repository is hosted
there, or contact the maintainer privately.

## Scope

Security-sensitive areas include:

- accidental collection of secrets from process command lines
- unexpected filesystem crawling
- unsafe parsing of local command output
- future process-control features such as stop/restart

Runtime Radar should not transmit local runtime data off-machine.
