# CSV, calendars and PDF reports

Use these optional packages together or individually on Windows, Linux, macOS and Android. From an application directory with SDK 0.85.0 or 1.0.0-rc.1, install the ones you need.

```sh
moi add moi-csv@0.2.0
moi add moi-datetime@0.2.0
moi add moi-pdf@0.2.0
```

[**Tally**](../examples/tally/) reads a selected CSV, counts logical records and exports a two-row report. Its [export library](../examples/tally/tally/exports.moi) keeps formatting separate from [document selection and saving](../examples/tally/main.moi). Run `moi deps .` before using hover help and signature tips in VS Code or Zed.

## Stream measurements to a PDF

This example accepts a binary input port containing rows of POSIX seconds, sensor name and voltage with no header. For example, the row `1710892800,ورودی,12.5` becomes a dated reading for Tehran. A binary output port receives a PDF. Load the zone and font once and run the conversion in a worker. The caller owns both ports.

```scheme
(import
  moi-csv:csv
  moi-datetime:dt
  moi-datetime/zones:zones
  moi-pdf:pdf
  moi-pdf/bundled:fonts)

(def zone (zones/open "Asia/Tehran"))
(def font (fonts/load-font))

(defn report [input output cancelled?]
  (def read-row (csv/reader input #\, cancelled? 256 3 1024))
  (defn next []
    (def row (read-row))
    (and (not (eof-object? row))
      (begin
        (unless (= (length row) 3)
          (error 'report "Expected three columns"))
        (let* [instant (string->number (car row))
               day (dt/local-date zone instant :jalali)]
          (list (dt/format-date day :fa) (cadr row) (caddr row))))))
  (pdf/write-report output font "Measurements"
    '("Date" "Sensor" "Volts") next cancelled?))
```

Write to a temporary file until the worker finishes, then replace the destination. Discard partial output on error or cancellation. The [document picker](documents.md) accepts whole bytevectors, so Tally buffers its small output and limits input to 16 MiB. Use ports for larger local files. OS printing and sharing are separate operations.

## Choose a format

**[moi-csv](https://github.com/moi-meta/moi-csv/tree/v0.2.0)** reads strict UTF-8 bytes or already-decoded text. It preserves empty fields and line breaks inside quotations. A reader returns one list per logical record, then EOF. A CSV condition carries one-based `row-number` and `column-number`. Check `cancelled?` before displaying a parse error. Use `write-row!` for lossless exchange. Use `write-safe-row!` to quote fields and prefix potential spreadsheet formulas with an apostrophe. This changes negative numbers too. Spreadsheet applications differ, especially after re-saving. See the [OWASP CSV guidance](https://owasp.org/www-community/attacks/CSV_Injection).

**[moi-datetime](https://github.com/moi-meta/moi-datetime/tree/v0.2.0)** distinguishes exact POSIX seconds from calendar days. Use `dt/utc`, a fixed offset or a named zone. A repeated local time raises unless you specify `:earlier` or `:later` in `dt/to-instant`. A skipped time always raises. Add days to a civil date to keep a local deadline, or add seconds to an instant to measure elapsed time. Gregorian dates support years 1–9999, Jalali dates 1278–1479. English and Persian formatting is independent of the chosen calendar. Named zones cover UTC years 1900–2100 from [IANA](https://www.iana.org/time-zones) 2026f. Upgrade the package pin to receive new zone rules.

**[moi-pdf](https://github.com/moi-meta/moi-pdf/tree/v0.2.0)** writes up to 512 A4 pages of 25 rows each, with a repeated heading and one to six columns. Return `:page-break` from the row procedure for an earlier break. Single-line labels must fit at 8 pt or larger and cannot exceed 256 characters. The writer embeds [Vazirmatn Regular](https://github.com/rastikerdar/vazirmatn/tree/v33.003) with a Unicode map. It supports English, unvocalized Persian including zero-width non-joiners, and common units. Keep mixed-direction labels short and separate units and names when reading order matters. Unsupported glyphs raise. It does not provide general paragraph layout, tagged PDF accessibility or a print dialog.

## Release footprint

The [reports suite](../tests/integration/reports.ss) built a disposable release without any of the three packages, then added each alone and finally all three. Values are compressed archive bytes above the baseline, including sample calls and notices. APK alignment and signing can change the deltas. Only an imported package contributes its assets.

| Target and artifact | Baseline | CSV | Date and time | PDF | Together |
| --- | ---: | ---: | ---: | ---: | ---: |
| Windows x64 ZIP | 4,003,797 | +8,015 | +119,607 | +95,800 | +219,196 |
| Android ARM64 unsigned APK | 5,125,821 | +6,876 | +122,512 | +96,428 | +217,312 |
| Android x86-64 test-signed APK | 5,440,506 | +4,096 | +122,972 | +94,388 | +217,360 |

Windows used the software renderer for smoke testing. The Android x86-64 emulator used the GPU renderer with a 16 KiB page size. ARM64 was build-only. The Android PDF probe streamed 5,000 rows over 200 pages to a counting port and checked retained Chez memory every 500 rows after a full collection. Its 8 MiB growth budget covers that test, not peak process memory. [Reproduce the checks](testing.md#report-packages).
