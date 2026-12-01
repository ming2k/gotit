# How to Create a Question Package

This guide walks through authoring an **EZP** (Easy Quiz Package) and importing it into GotIt. For the full field-by-field contract, see the [EZP Package Format reference](../reference/package-format.md).

---

## 1. Create the Package Folder

Create a folder for your question bank:

```text
my-question-bank/
├── data.json              # Required
└── images/                # Optional
    └── diagram.png
```

## 2. Write `data.json`

The file is a single JSON object. Start with the manifest:

```json
{
  "format": "ezp",
  "version": 2,
  "name": "General Science & Physics",
  "description": "Comprehensive fundamentals of mechanics and thermodynamics.",
  "nodes": []
}
```

Add chapters as `nodes`, and questions under each node's `questions` array:

```json
{
  "format": "ezp",
  "version": 2,
  "name": "General Science & Physics",
  "nodes": [
    {
      "title": "Classical Mechanics",
      "questions": [
        {
          "type": "multiple_choice",
          "content": "What is Newton's Second Law of Motion?",
          "choices": [
            { "key": "A", "content": "$F = ma$" },
            { "key": "B", "content": "$E = mc^2$" },
            { "key": "C", "content": "$p = mv$" }
          ],
          "answer": "A",
          "explanation": "Force equals mass times acceleration ($F = ma$)."
        }
      ],
      "children": [
        {
          "title": "Kinematics",
          "questions": [
            {
              "type": "fill_blank",
              "content": "In free fall near Earth's surface, $g \\approx$ __________ $\\text{m/s}^2$.",
              "answer": "9.8"
            }
          ]
        }
      ]
    }
  ]
}
```

Nest chapters by adding `children` arrays to any node (up to 10 levels deep).

## 3. Choose Question Types

| Type | Protocol String | Choices | Answer | Notes |
| :--- | :--- | :--- | :--- | :--- |
| Multiple Choice | `multiple_choice` | Required | Required (one key, or an array for multi-select) | One key grades on tap. Several keys make a multi-select question confirmed with **Check**. |
| True / False | `true_false` | Required (`A`/`B`) | Required (exactly one key) | Binary question. |
| Fill in the Blank | `fill_blank` | Not allowed | Required (one value) | Single text field. |
| Cloze | `cloze` | Not allowed | Derived from markers | Inline `{{answer}}` blanks. |
| Flashcard | `flashcard` | Not allowed | Not allowed | Flip card between `front` and `back`. |
| Passage | `passage` | Not allowed | Not allowed | Contains nested `questions`. |

For complete examples of every type, see the [format reference](../reference/package-format.md#question-object).

### Multi-select answers

List every correct key. The learner must select all of them, and nothing else, for the answer to count:

```json
{
  "type": "multiple_choice",
  "content": "Which sorting algorithms average $O(n \\log n)$?",
  "choices": [
    { "key": "A", "content": "Merge sort" },
    { "key": "B", "content": "Bubble sort" },
    { "key": "C", "content": "Quicksort" }
  ],
  "answer": ["A", "C"]
}
```

### Cloze answers

Write the answer directly in the text — there is no separate answer list:

```json
{
  "type": "cloze",
  "content": "AI is transforming how we {{live}} and how machines learn from {{data}}."
}
```

## 4. Reference Images (Optional)

Place files under `images/` and reference them with Markdown:

```json
{
  "type": "multiple_choice",
  "content": "Identify the shape below.\n\n![Diagram](images/diagram.png)",
  "choices": [{ "key": "A", "content": "A circle" }],
  "answer": "A"
}
```

## 5. Bundle the Package

Compress `data.json` (and `images/`, if present) **at the archive root** into a file ending in `.ezp`:

```bash
cd my-question-bank
zip -r ../my-question-bank.ezp data.json images/
```

> The `data.json` must sit at the archive root — do not zip the containing folder itself.

## 6. Import into GotIt

Open GotIt, tap **Import** on the library screen, and select your `.ezp` file. Import either succeeds fully or fails with a list of problems to fix; it never imports a partial bank. Re-importing an identical file is a safe no-op.

---

## Related

- [EZP Package Format reference](../reference/package-format.md)
- [Getting Started tutorial](../tutorials/getting-started.md)
