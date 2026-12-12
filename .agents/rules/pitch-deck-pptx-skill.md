---
trigger: always_on
description: Enforce using Anthropic's official pptx skill for all Gurukul.AI pitch deck generations and store deliverables in gurukul-ai-decks-and-demo-videos.
---

# Gurukul.AI Pitch Deck Generation Rule (Mandatory Anthropic pptx Skill)

Whenever the user prompts Antigravity to generate, edit, or update a **pitch deck** or **PowerPoint presentation (.pptx)** for the **Gurukul.AI platform** or any of its modules (gurukul-ai-bizops, gurukul-ai-admin, gurukul-ai-exam-prep-chat, gurukul-ai-question-bank-kb-rag, gurukul-ai-user-profile, etc.):

1. **Mandatory Skill Usage**: You **MUST** read and follow Anthropic's official **pptx** skill located at:
   - Workspace single source of truth: `C:\Users\amits\Workspace\Gurukul.AI\gurukul-ai-decks-and-demo-videos\gurukul-ai-platform\.agents\skills\pptx\SKILL.md`
   - Global fallback: `C:\Users\amits\.gemini\config\skills\pptx\SKILL.md`
2. **Deliverable Location**: Store all generated pitch decks (.pptx / .pdf) and supporting artefacts in the corresponding module folder under `C:\Users\amits\Workspace\Gurukul.AI\gurukul-ai-decks-and-demo-videos\`:
   - Platform-level decks: `gurukul-ai-platform\pitch-decks\`
   - Module-level decks: `gurukul-ai-<module>\pitch-decks\` (e.g., `gurukul-ai-bizops\pitch-decks\`, `gurukul-ai-admin\pitch-decks\`)
