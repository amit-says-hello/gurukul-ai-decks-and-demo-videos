---
name: portal-pitch-video-generator
description: >-
  Generates a compressed 3-minute (180-second) 1080p H.264 MP4 investor and pre-sales pitch video for web portals (such as Gurukul.AI portals) using full-view (1920x1080) live browser screen captures, animated cursor pointers, glowing callout annotations, opening/closing executive summaries, and strict Zero-CRUD modal inspection. Use this skill whenever the user asks to create a pitch, walkthrough, or demo video of a web portal.
---

# Web Portal Investor & Pre-Sales Pitch Video Generator

This skill standardizes the end-to-end workflow for creating a **3-minute (`180s`), full-view (`1920x1080`), compressed H.264 MP4 pitch video** (`~15–17 MB`) with animated cursor trajectories, click ripples, target highlight boxes, and explicit "HOW TO ACCESS" callouts — without requiring external tools like `ffmpeg` or `opencv`.

---

## Phase 1: Requirement Alignment & Storyboard Approval (Before Browser Capture)

1. **Read Context First**:
   - Read the `README.md` of both the frontend UI repository and its supporting backend service repository.
   - Read `App.tsx`, `Sidebar.tsx` (or navigation components), `Header.tsx`, and the individual view components to identify all navigation tabs, KPI cards, filters, and modal forms.
2. **Confirm Understanding & Storyboard First**:
   - If the user asks to confirm understanding before capturing, present a concise **3-Minute (`0:00 – 3:00`) Time-Coded Storyboard** covering:
     - Opening Executive Summary (first ~15–20 seconds)
     - Role-based Sign-In & Header/Theme Ergonomics
     - Every Left Navigation / Sidebar menu item
     - Interactive CTAs and Add/Edit/Review modals (strictly **Zero-CRUD**: open the form, annotate fields, and click **Cancel**)
   - Wait for user approval before launching the browser subagent.

---

## Phase 2: Full-View (`1920x1080`) Zero-CRUD Browser Capture

1. **Single Comprehensive `browser` Subagent Pass**:
   - Delegate the entire portal journey in **one** structured prompt to the `browser` subagent to minimize token usage.
   - Instruct the subagent to:
     - Configure viewport emulation to `1920x1080` (`deviceScaleFactor: 1`).
     - Log in with the user-supplied credentials.
     - Capture sequential full-view screenshots across every tab, filter, and open modal.
     - **Strict Zero-CRUD Rule**: Never save, toggle statuses, or submit forms. Only click CTAs to open modals, take a screenshot, and click **Cancel** (or close `X`).
     - Use a single `evaluate_script` call per view to collect exact center `(x, y)` coordinates and bounding boxes `{ left, top, width, height }` on the `1920x1080` viewport for every clicked button/nav item.
     - Return the chronological list of saved screenshot paths (`C:\Users\amits\.gemini\antigravity\brain\<subagent-id>\.system_generated\steps\<step>\media_0.png`) and pixel coordinates.
2. **Copy Screenshots to Current Conversation Scratch**:
   - Write a PowerShell script `copy_screens.ps1` to copy the captured `media_0.png` files into `<artifactDir>\scratch\screenshots\` with descriptive names (`01_signin_initial.png`, `02_signin_filled.png`, etc.).

---

## Phase 3: Native Windows Media Foundation H.264 MP4 Video Generation

Use the reusable C# `MfMp4Writer` & `PitchVideoBuilder` template in [MfMp4WriterTemplate.ps1](./scripts/MfMp4WriterTemplate.ps1) to compile and encode the `1920x1080` MP4 video directly inside the sandbox (`BypassSandbox: false`):

1. **Compression & Frame Rate Settings**:
   - **Resolution**: `1920x1080` (`PixelFormat.Format32bppRgb`, copied bottom-up into the `IMFMediaBuffer` so frames render right-side up).
   - **Frame Rate**: `10 fps` (`1,800 frames` = `180.0 seconds` / `3:00 minutes`).
   - **H.264 Bitrate**: `850,000 bps` (`850 kbps`) — produces razor-sharp 1080p UI text while keeping a 3-minute video compressed to **~15–17 MB** for effortless sharing.
   - **Fast Buffer Reuse**: Render 1 frame per step for cursor movement (`~12 frames`) and click ripple (`~6 frames`), then hold the annotated state in `10-frame (1s)` chunks using `writer.WriteFrame(canvas, chunk)` so the entire 1,800-frame video encodes in ~15 seconds.
2. **Visual Annotations & Pointers on Every Step**:
   - **Opening Summary Slides (`0:00 – 0:18`)**: 2 executive slides summarizing the portal's core value pillars and 7-module walkthrough agenda.
   - **Target Highlight Box**: Rounded amber border (`#F59E0B`) with outer glow and a top-left `STEP N` badge around the active UI component.
   - **"HOW TO ACCESS" Callout Card**: Dark glass panel (`rgba(15, 23, 42, 0.95)`) with a `"HOW TO ACCESS: ..."` header pill, bold title, 3 concise bullet points, and a vector arrow pointing directly to `CursorEnd`.
   - **Simulated Modal Overlay (When Needed)**: If a live queue (e.g., `PENDING` requests) has 0 items in the DB and Zero-CRUD prohibits creating test data, draw an authentic replica of the component's modal over the screenshot so the viewer still sees the modal workflow and **Cancel** action.
   - **Bottom Subtitle & Progress Bar**: Displays chapter title, `MM:SS / 03:00` timer, `"ZERO-CRUD MODE: READ-ONLY PORTAL WALKTHROUGH"` badge, full pitch narration caption, and an amber progress bar.

---

## Phase 4: Deliverable Packaging

1. Save the generated `.mp4` video and a time-coded walkthrough artifact (`.md`) in the conversation artifact directory (`<appDataDir>\brain\<conversation-id>\`) so the video embeds directly in the walkthrough artifact.
2. Copy the final `.mp4` video, `.md` walkthrough, and screenshot folder into `C:\Users\amits\Workspace\Gurukul.AI` (or the requested workspace folder) for immediate sharing.

