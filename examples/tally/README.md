# Tally

Count the words in a UTF-8 text file, count records in a CSV or inspect the files and folders directly inside a directory. On desktop, **Pop out report** opens a second canvas that follows subsequent selections.

```console
moi deps examples/tally
moi check examples/tally
moi test examples/tally
moi run examples/tally --target windows
moi build examples/tally --target x86_64 --release
```

1. Choose **Text**, **CSV** or **Folder**. Text counts whitespace-separated words and Unicode code points. CSV counts logical rows including headers, plus the widest row. A quoted newline stays inside one row. The 16 MiB picker limit applies to both file formats. Folder counts never open the files inside.
2. Choose **TXT** for the original summary, **CSV** for a spreadsheet with a UTC date, or **PDF** for a printable table with Gregorian and Jalali dates. Only counts are exported. Choose a new destination because confirming an existing file can replace it.
3. See [exports.moi](tally/exports.moi) for the formatting code. [main.moi](main.moi) keeps the picker on the app thread and runs counting and export work in a worker. Selections last for this session.

Read about [report packages](../../docs/reports.md), [document grants](../../docs/documents.md), [window events](../../docs/windows.md) and [release testing](../../docs/testing.md).
