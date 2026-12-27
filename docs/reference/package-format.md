# EZP Package Format (v2)

This is the authoritative specification of the **EZP** (Easy Quiz Package) format consumed by GotIt. A package is a ZIP archive with the `.ezp` extension containing a single `data.json` at its root and, optionally, image assets.

```text
my-question-bank.ezp
├── data.json              # Required: package manifest and question tree
└── images/                # Optional: assets referenced from question content
    ├── diagram.png
    └── chart.jpg
```

The format is **versioned and strictly validated**. Every field is checked by `PackageValidator` in the `ezp` package (`packages/ezp/lib/src/validation/package_validator.dart`); a package that violates any rule is rejected as a whole, with every problem reported together and located by JSON path. Nothing is imported partially.

A machine-readable [JSON Schema (draft 2020-12)](../../packages/ezp/schema/ezp-v2.schema.json) is generated from the same constants (`EzpSpec`). Use it for editor completion; `PackageValidator` remains authoritative for cross-field rules the schema cannot express. The `ezp` CLI validates, inspects, and packs packages with exactly the rules the app applies; see [ADR-0019](../adr/0019-standalone-ezp-package-and-cli.md).

---

## Root Object

```json
{
  "format": "ezp",
  "version": 2,
  "name": "General Science & Physics",
  "description": "Fundamentals of mechanics and thermodynamics.",
  "nodes": []
}
```

| Field | Type | Required | Notes |
| :--- | :--- | :--- | :--- |
| `format` | string | Yes | Must be exactly `"ezp"`. |
| `version` | integer | Yes | Must be exactly `2`. Any other value is rejected. |
| `name` | string | Yes | Display name of the bank. |
| `description` | string | No | Optional subtitle. |
| `nodes` | array | Yes | At least one node, containing at least one answerable question. |

Unknown fields at any level are rejected — this catches typos instead of silently ignoring them.

---

## Node Object

Nodes form the chapter hierarchy.

```json
{
  "title": "Chapter 1",
  "questions": [],
  "children": []
}
```

| Field | Type | Required | Notes |
| :--- | :--- | :--- | :--- |
| `title` | string | No | Chapter heading. |
| `questions` | array | No | Questions belonging directly to this node. |
| `children` | array | No | Nested nodes. Maximum nesting depth is 10. |

---

## Question Object

Every question is discriminated by its `type`. The allowed fields depend on the type:

| `type` | `choices` | `answer` | `content` | `questions` | `front`/`back` |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `multiple_choice` | required | required | required | forbidden | forbidden |
| `true_false` | required | required | required | forbidden | forbidden |
| `fill_blank` | forbidden | required (one value) | required | forbidden | forbidden |
| `cloze` | forbidden | forbidden (derived) | required | forbidden | forbidden |
| `flashcard` | forbidden | forbidden | forbidden | forbidden | required |
| `passage` | forbidden | forbidden | required | required (≥ 1) | forbidden |

Shared fields:

| Field | Type | Notes |
| :--- | :--- | :--- |
| `type` | string | One of the six type strings above. Unknown values are rejected. |
| `content` | string | Markdown with optional LaTeX (`$...$`, `$$...$$`) and image references. |
| `explanation` | string | Optional solution commentary. |
| `format` | string | Markdown dialect. Defaults to `"markdown"`. |

In `multiple_choice`, `true_false`, `fill_blank` and `passage` content, reserve the literal token `{{blank}}` for a visible answer slot. For example, `A{{blank}}，B{{blank}}。` displays two slots. The same rule applies to nested questions. The number of slots has no effect on `answer` or grading. In `cloze`, `{{blank}}` still encodes the answer `blank`.

### `multiple_choice` / `true_false`

```json
{
  "type": "multiple_choice",
  "content": "Which value equals $3^2 + 4^2$?",
  "choices": [
    { "key": "A", "content": "16" },
    { "key": "B", "content": "25" }
  ],
  "answer": "B",
  "explanation": "$9 + 16 = 25$."
}
```

- Choice `key` values must be unique and non-empty.
- `answer` is a single key or an array of keys. Every value must match a choice key, and no key may appear twice.
- `true_false` accepts exactly one answer.
- A `multiple_choice` question with more than one answer key is **multi-select**. In practice the learner selects choices and confirms with **Check**. Simulated tests record each change and reveal results after submission. The response is correct only when the selected set equals the answer set exactly; there is no partial credit. This is decided by `Question.isCorrectResponse` and `Question.isMultiSelect` in `lib/data/models/question.dart`.

```json
{
  "type": "multiple_choice",
  "content": "Which numbers are prime?",
  "choices": [
    { "key": "A", "content": "2" },
    { "key": "B", "content": "9" },
    { "key": "C", "content": "11" }
  ],
  "answer": ["A", "C"]
}
```

### `fill_blank`

```json
{
  "type": "fill_blank",
  "content": "The capital of Japan is __________.",
  "answer": "Tokyo"
}
```

- Exactly one answer value. The blank marker in `content` is cosmetic.

### `cloze`

```json
{
  "type": "cloze",
  "content": "Machine learning lets computers learn from {{data}} without explicit programming."
}
```

- Blanks are written inline as `{{answer}}`. The text inside the braces **is** the correct answer.
- The answer list is derived from the markers; the `answer` field must be omitted. The number of input fields always matches the number of markers, so they can never disagree.
- `{{` markers must be balanced and non-empty.

### `flashcard`

```json
{
  "type": "flashcard",
  "front": "**Front** of the card",
  "back": "**Back** of the card"
}
```

- Both `front` and `back` are required. `content`, `answer`, and `choices` are forbidden.

### `passage`

```json
{
  "type": "passage",
  "content": "A long reading passage...",
  "questions": [
    {
      "type": "multiple_choice",
      "content": "According to the passage, ...",
      "choices": [{ "key": "A", "content": "..." }],
      "answer": "A"
    }
  ]
}
```

- Sub-questions are listed under `questions` (there is no separate `sub_questions` key).
- At least one nested question is required. A passage must not contain another passage.

---

## Images

Reference a package asset with standard Markdown:

```markdown
![Diagram](images/diagram.png)
```

GotIt resolves paths relative to the extracted package directory. The reader rejects absolute file paths, paths that escape the package directory and symbolic links.

---

## Identity, Limits, and Validation

- **Identity:** a package's identity is the SHA-256 hash of the archive bytes. Importing the same file twice is a no-op (the second import reports a duplicate). The hash also names the on-disk asset directory.
- **Archive limits:** at most 5000 entries, 50 MB per entry, 200 MB total uncompressed, 100 MB archive size.
- **Exactly one** root-level `data.json` is permitted. The reader rejects nested copies and duplicate entry names, including names that resolve to the same normalized path.
- **Container integrity** requires a ZIP signature, a readable central directory and valid checksums for the manifest and assets.
- **Enforcement:** `EzpReader` (`packages/ezp/lib/src/archive/ezp_reader.dart`) applies these limits with `EzpLimits`; `ezp_reader_test.dart` covers each one.

---

## Related

- [How to Create a Question Package](../how-to/create-a-quiz-package.md)
- [ADR-0005: EZP Format v2](../adr/0005-ezp-format-v2-and-hard-reset.md)
- [ADR-0019: Standalone `ezp` Package, CLI, and JSON Schema](../adr/0019-standalone-ezp-package-and-cli.md)
