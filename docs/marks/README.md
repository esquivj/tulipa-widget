# Tool marks

Each tool's own mark, as its maker ships it. Fetched on Oct 30, 2026 with Juan's OK. The files here are
copied byte for byte from the brands' archives:

| File | Mark | From | Archive, sha256 |
| --- | --- | --- | --- |
| `Claude Spark - Clay.svg` | Claude's Spark | [anthropic.com/press-kit](https://www.anthropic.com/press-kit): `Anthropic media resources.zip`, `Claude logos/3 Claude Spark/SVG` | `c68ac92df86c825f95177e24016fcc9a8863a3fd4ca344fe6f0700b2c1e07151` |
| `OAI_OpenAI-Blossom_Black.svg`, `OAI_OpenAI-Blossom_White.svg` | OpenAI's Blossom, for Codex. OpenAI has no Codex mark. | [openai.com/brand](https://openai.com/brand/), Download logos: `openai-logos.zip`, `SVGs` | `c54e85ab5884228f89f0230dd8effa8d588cad78166fe954135f4afa553222db` |
| `Grok_Logomark_Dark.svg`, `Grok_Logomark_Light.svg` | Grok's logomark | [x.ai/legal/brand-guidelines](https://x.ai/legal/brand-guidelines), Download Logos: `SpaceXAI_Grok_Assets.zip` | `db9129acd4efc4c2202d25afe31b70281a79f8507f75520ab5e6b3356895a7e9` |

`ToolMark` in `Sources/RhythmKit/ToolMark.swift` draws each file's path data, copied as it is, and
`RhythmPalette.markHex` holds the files' colors. `ToolMarkTests` checks both against these files. Figma has the same
marks as the Tool mark component, with the `mark/*` variables for their colors.

The brands' pages put their terms like this:

- Use a mark only to refer to its tool.
- Use the files exactly as provided: no new colors and no edits.
- Never put a mark in Rhythm's own name or icon.
- Never use a mark in a way that suggests endorsement.
- Give each mark clear space.

The widget scales each mark to its own bounds and draws it in its file's colors. Where iOS tints the widget, it draws
the mark in the system's one ink.
