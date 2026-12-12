# Gurukul.AI Institutional Faculty Question Bank KB RAG Portal — 3-Minute Investor & Pre-Sales Pitch Video

> [!IMPORTANT]
> **Deliverable Summary**
> - **Video File (Artifact):** [Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4](file:///../demo-videos/Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4)
> - **Video File (Decks & Demo Videos Repo):** [Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4](file:///C:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-decks-and-demo-videos/gurukul-ai-question-bank-kb-rag/demo-videos/Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4)
> - **Format & Compression:** `1920x1080` Full HD • H.264 MP4 (`180.0s` / `3:00` exact duration • `1,800` frames at `10 fps`)
> - **Zero-CRUD Compliance:** 100% read-only walkthrough across both **Section 1 (Faculty Member: `amitsriv99@gmail.com`)** and **Section 2 (Admin User: `admin@gmail.com`)**—every tab, dropdown, read-only Hybrid RAG search, and modal (`Faculty Plans & Tiers`, `Drop Question Bank Database`, `Prompt & Response Inspector`) is inspected and closed via **Cancel** or **`X`** without modifying data.

---

## Embedded 3-Minute Investor Pitch Video

![Gurukul.AI Institutional Faculty Question Bank KB RAG Portal — 3-Minute Investor & Pre-Sales Pitch Video](../demo-videos/Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4)

---

## Architecture & Supporting Microservices Covered

```mermaid
flowchart LR
    UI["Institutional Faculty KB RAG Portal\n(http://127.0.0.1/kb/)"]
    KB["Question Bank KB RAG Service (:8080)\n/question-bank-kb-rag-rest/v1"]
    CFG["Config Props Service (:8085)\n/config-props-mgmt-rest/v1"]
    BIZ["BizOps Service (:8086)\n/bizops-service-rest/v1"]
    QD["Qdrant Hybrid Vector DB\n(Dense bge-small + Sparse BM25 + RRF)"]
    MDB["MongoDB (gurukul_ai_rag_db)\nCMS, Zero-Leakage Answers & Telemetry"]

    UI -->|Ingestion, Answers, Hybrid RAG,\nMini CMS & Admin Telemetry| KB
    UI -->|Dynamic Board/Class/Subject Lookups| CFG
    UI -->|Faculty Plans & Tiers + Quota UI| BIZ
    KB --> QD
    KB --> MDB
    KB -.->|Token Quota Checks & Async LLM Metering| BIZ
```

- **Frontend Portal:** [gurukul-ai-question-bank-kb-rag-ui](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-question-bank-kb-rag-ui/README.md)
- **Backend Service:** [gurukul-ai-question-bank-kb-rag-service](file:///c:/Users/amits/Workspace/Gurukul.AI/gurukul-ai-question-bank-kb-rag-service/README.md) (FastAPI + LangGraph + Ollama `qwen2.5:3b` + Gemini `gemini-3.6-flash` + LlamaIndex + Qdrant + MongoDB)

---

## Two-Section Storyboard & Timestamp Index (`0:00 – 3:00`)

| Timestamp | Section | Panel / Screen | Key Investor & Pre-Sales Takeaway |
| :--- | :--- | :--- | :--- |
| **`0:00 – 0:15`** | **Opening Summary** | Executive Architecture & Two-Section Overview | Introduces the Institutional Faculty KB RAG Portal (`http://127.0.0.1/kb/`), dual-mode LangGraph AI ingestion, Zero-Leakage Answers, Qdrant Hybrid RAG, and Admin Telemetry. |
| **`0:15 – 0:22`** | **Section 1 (`FACULTY`)** | Sign-In as `amitsriv99@gmail.com` | Authenticates the Faculty member via IAM (`:8082`). |
| **`0:22 – 0:31`** | **Section 1 (`FACULTY`)** | `Upload Question Bank` & Dynamic Dropdowns | Highlights 6-tier metadata hierarchy (`Exam/Board`, `Year`, `Round`, `Set`, `Class`, `Subject`) powered by Config Props (`:8085`), OCR option, and Local/Cloud AI Processing Modes. |
| **`0:31 – 0:39`** | **Section 1 (`FACULTY`)** | `Upload Syllabus Guide` Sub-Tab | Showcases hierarchical curriculum ingestion (`Unit (+ Marks) → Chapter → Topic → Sub-Topic`) powering syllabus-grounded AI question generation (`T=0.2`). |
| **`0:39 – 0:47`** | **Section 1 (`FACULTY`)** | `Upload Answers & Solutions` (Zero-Leakage Store) | Displays isolated `cms_question_bank_answers` store with live published Question Bank cards and Answer Coverage progress bars (`5/5 Questions 100%`). |
| **`0:47 – 0:56`** | **Section 1 (`FACULTY`)** | `Semantic Search` ➔ `Question Banks` (`Ohm's law`) | Live read-only Hybrid RAG query (STEM Query Rewriter + Qdrant Dense/Sparse BM25 + RRF + Cross-Encoder Reranker) returning ranked matches with `CorrelationId`. |
| **`0:56 – 1:04`** | **Section 1 (`FACULTY`)** | `Semantic Search` ➔ `Syllabus Guides` (`electricity`) | Live read-only curriculum search returning ranked CBSE Class 10 Science syllabus chunks with Cross-Encoder scores (`0.5251`, `0.4915`), Unit Marks, and Keywords. |
| **`1:04 – 1:18`** | **Section 1 (`FACULTY`)** | `Ingestion Workflow Management` (Mini CMS: `All` & `Published`) | Walks through the `DRAFT → PREVIEW → ASSIGN / REVIEW → PUBLISH / REJECT` editorial governance workflow and `Published` filter view. |
| **`1:18 – 1:35`** | **Section 1 (`FACULTY`)** | **`Faculty Plans & Tiers`** Modal (Top & Lower Views) | Tours the live BizOps (`:8086`) institutional subscription modal showing Active **Faculty Pro Max Plan** (`500,000` daily tokens), **Standard** (`₹0`), **Faculty Pro** (`₹6,999`), and **Faculty Pro Max** (`₹12,999`) comparison and upgrade CTAs (closed Zero-CRUD). |
| **`1:35 – 1:49`** | **Section 2 (`ADMIN`)** | Sign-In as `admin@gmail.com` & Admin Header Switcher | Highlights the Admin-only top header switcher (`Workspace Dashboard` & red `Admin Dashboard` buttons) hidden from standard Faculty users. |
| **`1:49 – 2:06`** | **Section 2 (`ADMIN`)** | Admin Database Maintenance & `Drop Question Bank Database` Modal | Showcases `Re-index` and `Drop` controls, opens the 6-field selective metadata deletion modal (`DropDatabaseModal`), and clicks **Cancel** (Zero-CRUD). |
| **`2:06 – 2:22`** | **Section 2 (`ADMIN`)** | `Gurukul Admin Dashboard` — `Executive Overview` (`30 Days` & `All Time`) | Tours global Date Range presets (`All Time` showing `111 CMS Audit Events`, `34 Semantic Searches`, `75.3% Recall Proxy`, `7 LLM Queries`) and multi-model breakdowns. |
| **`2:22 – 2:30`** | **Section 2 (`ADMIN`)** | Admin Dashboard ➔ `CMS Audit Logs` | Immutable paginated audit trail (`cms_workflow_audit_logs`) with Action and Role filters. |
| **`2:30 – 2:38`** | **Section 2 (`ADMIN`)** | Admin Dashboard ➔ `Semantic Search Metrics` | RAG observability across Question Bank & Syllabus searches (`7.684s` Avg Latency, `30.2%` Relevance, `75.3%` Recall Proxy, `11.8%` Zero-Result Rate). |
| **`2:38 – 2:54`** | **Section 2 (`ADMIN`)** | Admin Dashboard ➔ `LLM Queries & Telemetry` + `Prompt & Response Inspector` | Displays `100.0%` Success Rate, `11,640` Total Tokens across `gemini-3.6-flash` and `qwen2.5:3b`, and opens the verbatim **Prompt & Response Inspector** modal (`T=0.2`). |
| **`2:54 – 3:00`** | **Closing Summary** | Executive Investor Summary | Recaps institutional authoring velocity, zero-leakage assessment publishing, Hybrid STEM RAG, and full Admin observability. |

---

## Full-View (`1920x1080`) Portal Captures Gallery

````carousel
![01 — Section 1: Faculty Sign-In (amitsriv99@gmail.com)](./screenshots/kb_01_faculty_login.png)
<!-- slide -->
![02 — Section 1: Upload Question Bank & Dynamic Metadata Dropdowns](./screenshots/kb_02_faculty_upload_qb.png)
<!-- slide -->
![03 — Section 1: Upload Syllabus Curriculum Guide](./screenshots/kb_03_faculty_upload_syllabus.png)
<!-- slide -->
![04 — Section 1: Upload Answers & Solutions (Isolated Zero-Leakage Store)](./screenshots/kb_04_faculty_answers_solutions.png)
<!-- slide -->
![05 — Section 1: Hybrid Semantic Search — Question Banks (Ohm's law)](./screenshots/kb_05_faculty_search_qb.png)
<!-- slide -->
![06 — Section 1: Hybrid Semantic Search — Syllabus Guides (electricity)](./screenshots/kb_06_faculty_search_syllabus.png)
<!-- slide -->
![07 — Section 1: Ingestion Workflow Management (Mini CMS — All Workflows)](./screenshots/kb_07_faculty_cms_all.png)
<!-- slide -->
![08 — Section 1: Mini CMS — Published Workflows](./screenshots/kb_08_faculty_cms_published.png)
<!-- slide -->
![09 — Section 1: Faculty Plans & Tiers Modal (Top View — Active Faculty Pro Max)](./screenshots/kb_09_faculty_plans_top.png)
<!-- slide -->
![10 — Section 1: Faculty Plans & Tiers Modal (Quotas, Features & CTAs)](./screenshots/kb_10_faculty_plans_bottom.png)
<!-- slide -->
![11 — Section 2: Admin Sign-In (admin@gmail.com)](./screenshots/kb_11_admin_login.png)
<!-- slide -->
![12 — Section 2: Admin Workspace Dashboard & Header Switcher](./screenshots/kb_12_admin_workspace_header.png)
<!-- slide -->
![13 — Section 2: Admin Database Maintenance (Re-index & Drop Controls)](./screenshots/kb_13_admin_db_maintenance.png)
<!-- slide -->
![14 — Section 2: Drop Question Bank Database Modal (Zero-CRUD Cancel)](./screenshots/kb_14_admin_drop_modal.png)
<!-- slide -->
![15 — Section 2: Gurukul Admin Dashboard — Executive Overview (30-Day Window)](./screenshots/kb_15_admin_dashboard_overview.png)
<!-- slide -->
![16 — Section 2: Gurukul Admin Dashboard — All Time Window](./screenshots/kb_16_admin_dashboard_alltime.png)
<!-- slide -->
![17 — Section 2: Admin Dashboard — CMS Audit Logs](./screenshots/kb_17_admin_cms_audit_logs.png)
<!-- slide -->
![18 — Section 2: Admin Dashboard — Semantic Search Metrics](./screenshots/kb_18_admin_search_metrics.png)
<!-- slide -->
![19 — Section 2: Admin Dashboard — LLM Queries & Telemetry](./screenshots/kb_19_admin_llm_telemetry.png)
<!-- slide -->
![20 — Section 2: LLM Prompt & Response Inspector Modal](./screenshots/kb_20_admin_llm_inspector_modal.png)
````
