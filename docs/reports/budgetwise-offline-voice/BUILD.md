# Build the IEEE voice report

`budgetwise-offline-voice.tex` is the editable source. It uses the published IEEEtran conference class with XeTeX, AMS Math, Booktabs, TabularX, Hyperref, and Fontspec. The Arabic examples use the PakType Naskh Basic font. Body text uses the Nimbus Roman family on systems with the Fedora URW font layout and TeX Gyre Termes elsewhere.

Compile with Tectonic or a XeLaTeX installation that has those fonts and packages.

    tectonic budgetwise-offline-voice.tex

The referenced repository snapshot and dataset run identifiers appear in the report. No dataset payload or model files are needed to typeset this document. The author credit uses the BudgetWise Git identity. No university affiliation was supplied.
