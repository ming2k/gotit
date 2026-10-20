# Documentation Style Guide

This document defines the writing, taxonomy, and hyperlink standards for all documentation in **GotIt**.

---

## 1. Documentation Taxonomy (Diátaxis Framework)

Documentation is structured into four distinct quadrants plus technical architecture records:

1. **Tutorials** (`docs/tutorials/`): Learning-oriented. Step-by-step guidance for beginners to achieve initial success.
2. **How-To Guides** (`docs/how-to/`): Task-oriented. Practical recipes showing how to solve specific, real-world problems.
3. **Reference** (`docs/reference/`): Information-oriented. Technical descriptions, API signatures, database schemas, and mathematical algorithms.
4. **Explanation** (`docs/explanation/`): Understanding-oriented. Discursive discussion clarifying architectural decisions, domain models, and background concepts.
5. **Architecture Decision Records** (`docs/adr/`): Decision-oriented. Context, alternatives, and consequences of significant technical choices.
6. **Developer & QA Guides** (`docs/dev/`): Internal development standards, manual testing playbooks, and release verification checklists.

---

## 2. Hyperlink Standards

1. **Relative Paths**: All cross-references between documentation files must use explicit relative paths (e.g. `[Manual Testing Guide](../manual-testing.md)`).
2. **Never Use Absolute File URLs**: Never write hardcoded local paths (e.g. `file:///...` or `/home/...`) or absolute web URLs to local files.
3. **Target Existence**: Every relative link must resolve to a valid file. Dead links block verification.
4. **Anchor Hygiene**: When linking to section headers, use clean GitHub-flavored kebab-case anchors matching the heading text.

---

## 3. Formatting & Markdown Conventions

1. **Header Hierarchy**:
   - Exactly one `# Level 1 Heading` per file at line 1.
   - Subsections must descend logically: `## Level 2`, followed by `### Level 3`. Never skip heading levels.
2. **Code Blocks**:
   - Always declare an explicit language identifier on fenced code blocks (e.g. `dart`, `bash`, `yaml`, `json`, `sql`). Never leave code fences untyped.
3. **Lists and Tables**:
   - Use clean Markdown tables with aligned column headers.
   - Use `-` for unordered bullet points and `1.` for sequential procedures.

---

## 4. Tone and Quality

1. **Pragmatic and Objective**: Write in active, direct, and unambiguous language. Focus on verifiable mechanisms.
2. **Mechanisms Over Aspirations**: When describing behavioral constraints, specify the enforcing class, service, database constraint, or test suite.
3. **Zero Dead Links**: Ensure all cross-references between guides and references resolve accurately.
