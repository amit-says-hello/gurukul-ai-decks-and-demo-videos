# Gurukul.AI — Investor Pitch Decks, Demo Videos & Agentic AI Artefacts

Centralized repository for all **investor pitch decks**, **pre-sales demo videos**, **annotated walkthrough guides**, **full-view (`1920x1080`) screen captures**, and **Google Antigravity GenAI / Agentic AI skills and rendering scripts** used to generate sales, pre-sales, and investor-facing collateral across the **Gurukul.AI** platform.

---

## Repository Structure & Naming Convention

Every module has its own top-level folder prefixed with **`gurukul-ai-`**, alongside **`gurukul-ai-platform/`** for platform-wide assets and reusable Antigravity skills:

```text
gurukul-ai-decks-and-demo-videos/
├── .gitignore
├── LICENSE
├── README.md
├── gurukul-ai-platform/                        # Platform-level skills, decks & overview videos
│   ├── .agents/
│   │   └── skills/
│   │       └── portal-pitch-video-generator/   # Reusable Antigravity skill for 3-min 1080p MP4 videos
│   │           ├── SKILL.md
│   │           └── scripts/
│   │               └── MfMp4WriterTemplate.ps1
│   ├── demo-videos/                            # Platform-wide investor & overview videos
│   └── pitch-decks/                            # Platform-wide investor pitch decks
│
├── gurukul-ai-bizops/                          # BizOps & Subscription Governance Portal
│   ├── artefacts/
│   │   ├── bizops_investor_pitch_video_walkthrough.md
│   │   ├── scripts/
│   │   │   └── generate_bizops_pitch_video.ps1
│   │   └── screenshots/                        # 18 full-view (1920x1080) portal captures
│   ├── demo-videos/
│   │   └── Gurukul_AI_BizOps_Investor_Pitch_Video.mp4
│   └── pitch-decks/
│
└── gurukul-ai-admin/                           # Admin Control Center (IAM, RBAC, Profiles & Configs)
    ├── artefacts/
    │   ├── admin_investor_pitch_video_walkthrough.md
    │   ├── scripts/
    │   │   └── generate_admin_pitch_video.ps1
    │   └── screenshots/                        # 20 full-view (1920x1080) portal captures
    ├── demo-videos/
    │   └── Gurukul_AI_Admin_Investor_Pitch_Video.mp4
    └── pitch-decks/
```

### Planned Module Sub-Folders

As collateral is generated for additional Gurukul.AI portals and services, follow the same `gurukul-ai-<module>/` layout:
- `gurukul-ai-exam-prep-chat/` — Student Exam Prep AI Chat Portal
- `gurukul-ai-question-bank-kb-rag/` — Institutional Faculty Question Bank KB RAG Portal
- `gurukul-ai-user-profile/` — Self-Service User Profile Management Portal

---

## Available Demo Videos & Walkthroughs

| Module | Demo Video (1080p H.264 MP4) | Duration & Size | Walkthrough Guide | Supporting Microservices Covered |
| :--- | :--- | :--- | :--- | :--- |
| **BizOps & Subscription Governance** | [`Gurukul_AI_BizOps_Investor_Pitch_Video.mp4`](./gurukul-ai-bizops/demo-videos/Gurukul_AI_BizOps_Investor_Pitch_Video.mp4) | `3:00` (`180s`) • `16.52 MB` | [`bizops_investor_pitch_video_walkthrough.md`](./gurukul-ai-bizops/artefacts/bizops_investor_pitch_video_walkthrough.md) | `gurukul-ai-bizops-service` (`:8086`), `gurukul-ai-email-notification-service` |
| **Admin Control Center** *(2 Sections: `SUPER-ADMIN` & `ADMIN`/`SYS-ADMIN`)* | [`Gurukul_AI_Admin_Investor_Pitch_Video.mp4`](./gurukul-ai-admin/demo-videos/Gurukul_AI_Admin_Investor_Pitch_Video.mp4) | `3:00` (`180s`) • `16.44 MB` | [`admin_investor_pitch_video_walkthrough.md`](./gurukul-ai-admin/artefacts/admin_investor_pitch_video_walkthrough.md) | `gurukul-ai-user-iam-and-rbac-mgmt-service` (`:8082`), `gurukul-ai-user-profile-mgmt-service` (`:8083`), `gurukul-ai-config-props-mgmt-service` (`:8085`) |
| **Institutional Faculty Question Bank KB RAG** *(2 Sections: `FACULTY` & `ADMIN`)* | [`Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4`](./gurukul-ai-question-bank-kb-rag/demo-videos/Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4) | `3:00` (`180s`) � `16.76 MB` | [`kb_rag_investor_pitch_video_walkthrough.md`](./gurukul-ai-question-bank-kb-rag/artefacts/kb_rag_investor_pitch_video_walkthrough.md) | `gurukul-ai-question-bank-kb-rag-service` (`:8080`), `gurukul-ai-config-props-mgmt-service` (`:8085`), `gurukul-ai-bizops-service` (`:8086`) |

---

## Production Standards & Antigravity Skill

All portal pitch videos in this repository are produced using the reusable **`portal-pitch-video-generator`** Antigravity skill stored at [`gurukul-ai-platform/.agents/skills/portal-pitch-video-generator/SKILL.md`](./gurukul-ai-platform/.agents/skills/portal-pitch-video-generator/SKILL.md):

1. **Strict Zero-CRUD Policy:** Live portal journeys never create, update, or delete production/demo data. Interactive forms and modals are opened for visual inspection and closed via **Cancel** or **`X`**.
2. **Full-View `1920x1080` Captures:** Every screen is captured at `1920x1080` desktop resolution with animated cursor pointers, click ripples, glowing callout annotations, and investor narration subtitles.
3. **Lightweight Shareable Compression:** Encoded natively on Windows via Media Foundation (`IMFSinkWriter`) into **1080p H.264 MP4** (`~16 MB` for a 3-minute video) so it can be shared effortlessly over email, Slack, or investor data rooms without external dependencies (`ffmpeg` not required).

---

## Contributing New Module Decks & Videos

1. Create a module folder named `gurukul-ai-<module>/` with `artefacts/`, `demo-videos/`, and `pitch-decks/` sub-folders.
2. Place module-specific Antigravity skills, storyboard markdowns, screenshots, and rendering scripts inside `artefacts/` (or `.agents/skills/` for module-specific skills).
3. Place final compressed `.mp4` videos in `demo-videos/` and final `.pptx` / `.pdf` decks in `pitch-decks/`.
4. Update the **Available Demo Videos & Walkthroughs** table in this `README.md`.
