# Package-defined forms

A package can teach VS Code and Zed how to explain and format its own macros. Ship a Chez library and an optional `moi-editor.json` together. The app chooses an import and keeps the usual moi reader, names, records and event vocabulary.

## Try a published form

From your project directory, run `moi add moi-forms@0.5.0`. Try this in a `.moi` file.

```scheme
(import moi-forms:forms)

(defn errors-for [title code]
  (forms/validate-fields
    [title title (forms/required "Enter a title")]
    [code code (forms/max-length 6 "Use six characters or fewer")]))
```

`(errors-for "" "1234567")` returns `((title . "Enter a title") (code . "Use six characters or fewer"))`. Each row starts with a literal identifier, followed by a value and at least one rule. Values and rule expressions run once, left to right. The first failing rule determines the message for each field.

Hover over `forms/validate-fields`, jump to its definition or repeat `title` as the second key. The diagnostic points to the duplicate. Change the alias to `check` and the example on hover will use `check/required`. See the [package source](https://github.com/moi-meta/moi-forms/blob/v0.5.0/src/moi-forms.sls), [Daybreak](../examples/daybreak/day/model.moi) and the [report app](../tests/ecosystem/main.moi).

## Write a small extension

Start with a procedure if ordinary evaluation works. Use a macro for a scoped binding, a new clause shape or deliberate control over evaluation. In a directory called `attempt`, create `moi-package.json`, a README and a license.

```json
{"name":"attempt","version":"0.1.0"}
```

Save the following library as `src/attempt.sls`. It binds a successful lookup for the body and returns `#f` on a failed lookup.

```scheme
(library (attempt)
  (export when-found)
  (import (chezscheme))
  (define-syntax when-found
    (syntax-rules ()
      [(_ [name] lookup first more ...)
       (let ([result lookup])
         (and result (let ([name result]) first more ...)))])))
```

Chez gives `result` a fresh binding. The lookup runs once and the caller's `name` comes into scope only in the body. Prefer `syntax-case` and `syntax-violation` when the compiler should reject a particular part of a form with a custom message. Keep syntax objects intact through expansion. Building the whole output with `syntax->datum` loses binding and location information.

Place `moi-editor.json` beside the manifest.

```json
{
  "schema": 1,
  "libraries": {
    "attempt": {
      "when-found": {
        "signatures": [["[name]", "lookup", "body ..."]],
        "summary": "Evaluate lookup once. Bind a successful result to name in the body.",
        "returns": "The last body value, or #f when lookup fails.",
        "example": "(@ [row] (assq 'name fields) (cdr row))",
        "syntax": {"layout": "body", "header": 2, "bind": 1}
      }
    }
  }
}
```

From the parent directory, try a local release with a disposable project.

```sh
moi publish attempt --output out
moi new Contact
moi add out/attempt-0.1.0.zip --project Contact
```

Save this as `Contact/tests/lookup.moi` and run `moi test Contact`.

```scheme
(import
  (open moi/test)
  attempt:find)

(test "The caller keeps its own result binding"
  (let [result 7 calls 0]
    (expect (find/when-found [row] (begin (set! calls (+ calls 1)) '(name . 5))
              (+ result (cdr row))) => 12)
    (expect calls => 1)
    (expect (find/when-found [row] #f (error 'lookup "unexpected body")) => #f)))
```

Run `moi fmt Contact` and `moi lint Contact --check`. Try `(find/when-found row value)` to see a malformed binder and a missing body. Run `moi check` on a trusted app to exercise real macro expansion. When a macro produces a control, the [live inspector](development.md) can follow the application call site and the template in the library. The [inspector test](../tests/picker.ss) checks this through a renamed import and reordered list items.

## Metadata reference

Schema 1 accepts UTF-8 JSON up to 256 KiB. Put each library under its source path without `src/` or `.sls`. For example, `(attempt query)` uses `attempt/query`. Entries use the definition's original exported name. Restore verified packages with `moi deps .` after cloning. The editor reads the source and metadata selected by the exact archive checksum. It neither downloads packages nor runs their transformers. Use the same SDK and restore pins before formatting in CI.

- Every entry needs `summary`, `returns` and `example`. Use short plain text and avoid triple backticks, which would close a code fence. The example substitutes `@` with the current name and `%` with its namespace, including the slash. These substitutions apply to every occurrence.
- `signatures` is optional. Supply a list of argument lists, one per arity. For a zero-argument call, pair `[[]]` with an example like `(@)`. For a value like `dt/utc`, use `[]` and the bare example `@`. Omit it to use inferred arguments. A trailing `...` denotes rest arguments. A declaration accepts up to 32 signatures of up to 64 parameters each. Text fields hold up to 4,096 characters.
- `syntax` applies to a resolved `define-syntax` binding. A different package, a local binding, a quoted list or an unimported spelling cannot activate the rule. Omit this object for procedures and for macros needing only help.

| Layout | Meaning |
| --- | --- |
| `{"layout":"body","header":2,"bind":1}` | Keep two header arguments together. Put each body expression on its own line. The first header argument must be `[name]`. Its name is visible in the body. |
| `{"layout":"rows","minItems":3,"unique":true}` | Require one or more rows with at least three items each. With `unique`, each first item must be a distinct identifier. |
| `{"layout":"clauses","clauses":{"receive":{"arguments":2,"bind":2},"timeout":{"arguments":1,"last":true}}}` | Each arm has the shape `[(keyword args ...) body ...]`. Complete keywords and check arity. The second receive argument binds a name in that arm only. A timeout may occur only at the end. At least one ordinary arm is required. |

Since SDK 0.82.0 a rows rule can include `"header":1` to leave a schema name on the first line and `"maxItems":3` to allow a field, default and optional validator. Both editor clients and `moi lint` skip the header when checking duplicate fields. The maximum must be at least the minimum. Older SDKs reject these additions, so set the package SDK minimum accordingly.

Positions start at one. Omit `bind` or use zero for no binding. Counts are integers up to 64. `minItems` starts at one. `unique` and `last` default to false. Unknown keys and missing library paths are rejected. The compiler remains authoritative for types, semantics and complex grammar. See [channel forms](https://github.com/moi-meta/moi-channels/blob/v0.3.0/moi-editor.json) for all three channel macros.

## Publish and upgrade

### Public reference metadata in moi 1.1

Use schema 2 to publish checked API help. Keep one entry for each exported declaration. Re-exports inherit the original documentation within the package. Put entries in the defining library. In the following example `src/my-format.sls` exports a procedure with one or two arguments.

```json
{
  "schema": 2,
  "libraries": {
    "my-format": {
      "label": {
        "summary": "Format a quantity with an optional unit.",
        "returns": "A new string.",
        "parameters": {
          "value": {"type": "number", "description": "Quantity to display."},
          "unit": {"type": "string", "description": "Suffix appended verbatim.", "default": "empty string"}
        },
        "example": "(@ 42)",
        "examples": ["(@ 12 \" V\")"],
        "since": "0.1.0",
        "errors": "An invalid quantity raises an error."
      }
    }
  }
}
```

Inherit procedure signatures from source. For macros or indirect calls, use `signatures` to show the public shapes. Use a parameter's public name as its key, omitting a trailing ellipsis. Include a text `default` for optional parameters. Types describe the expected value to a reader. They have no effect on compilation.

Optional text fields include `platforms` for host differences, `lifecycle` for thread and cleanup rules, `since` for the first supported version and `deprecated` for the replacement and migration. `related` lists sibling exports. `examples` and `related` each allow up to 16 entries. Use `@` for this binding and `%` before a sibling name so examples follow the import alias. Package prose stays plain text. Links to the trusted public reference come from the SDK and the verified release identity.

Run `moi publish my-format --output out` with SDK 1.1 or later. Schema 2 adds publication checks for missing or stale help, arity, procedure parameters, sibling names and readable examples. Run complete snippets in a consumer test as well. The reference generator reads library declarations as data and never executes untrusted examples or package code. Schema 1 remains readable for older releases. Use a new version and set the SDK minimum to 1.1.0 for schema 2.

The same validation runs on local packaging, publishing and dependency restore. Run `moi test --suite extensions` from the SDK checkout to exercise authoring, two consumer projects and both editors' shared server. Keep tests for syntax errors, single evaluation, hygiene and equivalence to ordinary procedures in your own package too.

[Publish a new immutable archive](plugins.md) with an SDK minimum of 0.71.0 or later in the registry. Older SDKs reject the extra file. A metadata change needs a new package version and hash. Existing pins stay unchanged. SDK 0.71.0 retains help for older catalog archives by checksum. The metadata is tooling input and is excluded from app releases. Review package code before building because the compiler can run arbitrary Scheme at expansion time.
