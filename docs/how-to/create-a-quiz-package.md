# How to Create a Question Package

This guide explains how to structure, format, and bundle an **EZP** (Easy Quiz Package) archive for import into **GotIt**.

---

## Package Structure

A question package is a compressed archive with the `.ezp` file extension (short for **E**asy Qui**z** **P**ackage). Only the `.ezp` format is supported for importing question banks into GotIt.

Inside the root of the archive:

```
my-question-bank.ezp
├── data.json              # Required: Questions and chapter hierarchy schema
└── images/                # Optional: Referenced image media
    ├── diagram1.png
    └── diagram2.jpg
```

---

## `data.json` Schema

The root of `data.json` is a JSON object with the following fields:

```json
{
  "schema_version": "1.0",
  "name": "General Science & Physics",
  "description": "Comprehensive fundamentals of mechanics and thermodynamics.",
  "icon": "science",
  "nodes": [
    {
      "title": "Classical Mechanics",
      "questions": [
        {
          "content": "What is Newton's Second Law of Motion?",
          "choices": [
            { "key": "A", "content": "$F = ma$" },
            { "key": "B", "content": "$E = mc^2$" },
            { "key": "C", "content": "$v = u + at$" },
            { "key": "D", "content": "$p = mv$" }
          ],
          "answer": "A",
          "explanation": "Newton's second law states force equals mass times acceleration ($F = ma$).",
          "question_type": "multiple_choice"
        }
      ],
      "children": [
        {
          "title": "Kinematics",
          "questions": [
            {
              "content": "In free fall near Earth's surface, acceleration due to gravity is approximately _______ $\\text{m/s}^2$.",
              "answer": "9.8",
              "explanation": "$g \\approx 9.8 \\text{ m/s}^2$ at sea level.",
              "question_type": "fill_blank"
            }
          ]
        }
      ]
    }
  ]
}
```

---

## Supported Question Types

| Type Name | Protocol String | Choices Required | Format Behavior |
| :--- | :--- | :--- | :--- |
| **Multiple Choice** | `multiple_choice` | Yes | Renders selectable choice cards with instantaneous verification. |
| **True / False** | `true_false` | Yes (`A`/`B`) | Binary true/false question. |
| **Fill in the Blank** | `fill_blank` | No | Text field input compared against `answer`. |
| **Cloze** | `cloze` | No | Multiple blanks separated by semicolons (`live;data`) or JSON array `["live", "data"]`. |
| **Flashcard** | `flashcard` | No | 3D perspective flip card between `front_template` and `back_template`. |
| **Passage** | `passage` | No | Parent context displayed above nested `sub_questions`. |

---

## Bundling the Package

To create the `.ezp` file from your terminal:

```bash
# Navigate to the folder containing data.json
cd my-quiz-folder

# Bundle into archive
zip -r ../my-question-bank.ezp data.json images/
```

Once zipped, transfer the `.ezp` file to your device or import via the top-bar **Import** button in GotIt.
