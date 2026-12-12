# Reusable Windows Media Foundation H.264 MP4 Encoder & Annotation Engine Template
# Copy and customize the StepSpec list in your conversation's scratch\generate_pitch_video.ps1 script.

$ErrorActionPreference = "Stop"

# See C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\scratch\generate_pitch_video.ps1
# Key parameters for 3-minute (180s) compressed 1080p video:
# - Width: 1920, Height: 1080
# - FPS: 10 (Total frames = 1800 for 180 seconds)
# - Bitrate: 850000 (850 kbps -> ~16.5 MB for 3 minutes at 1080p)
# - Bottom-up row copy in WriteFrame() ensures RGB32 bitmaps are right-side up in H.264 output.

