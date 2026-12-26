# Documentation Style Guide

For placement and audience boundaries see [documentation contracts](documentation.md).

## 1. Hyperlink Standards

1. **Relative Paths**: All cross-references between documentation files must use explicit relative paths (e.g. `[Manual Testing Guide](../guides/manual-testing.md)`).
2. **Never Use Absolute File URLs**: Never write hardcoded local paths (e.g. `file:///...` or `/home/...`) or absolute web URLs to local files.
3. **Target Existence**: Every relative link must resolve to a valid file. Dead links block verification.
4. **Anchor Hygiene**: When linking to section headers, use clean GitHub-flavored kebab-case anchors matching the heading text.

---

## 2. Formatting & Markdown Conventions

1. **Header Hierarchy**:
   - Exactly one `# Level 1 Heading` per file at line 1.
   - Subsections must descend logically: `## Level 2`, followed by `### Level 3`. Never skip heading levels.
2. **Code Blocks**:
   - Always declare an explicit language identifier on fenced code blocks (e.g. `dart`, `bash`, `yaml`, `json`, `sql`). Never leave code fences untyped.
3. **Lists and Tables**:
   - Use clean Markdown tables with aligned column headers.
   - Use `-` for unordered bullet points and `1.` for sequential procedures.

---

## 3. Tone and Quality

1. **Pragmatic and Objective**: Write in active, direct, and unambiguous language. Focus on verifiable mechanisms.
2. **Mechanisms Over Aspirations**: When describing behavioral constraints, specify the enforcing class, service, database constraint, or test suite.
3. **Zero Dead Links**: Ensure all cross-references between guides and references resolve accurately.
