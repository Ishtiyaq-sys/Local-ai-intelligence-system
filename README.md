# Local AI Intelligence System

A self-hosted AI research assistant that runs on local models through Ollama. It chats, researches the web, answers questions from your own documents, and analyses audio, video, images and links, with a React UI on top of a FastAPI backend.

<!-- TODO: if you add a LICENSE file, put the MIT badge back here. -->
![Python](https://img.shields.io/badge/Python-3.10+-blue.svg)
![FastAPI](https://img.shields.io/badge/FastAPI-backend-009688.svg)
![React](https://img.shields.io/badge/React-18-61DAFB.svg)
![Ollama](https://img.shields.io/badge/LLMs-Ollama-black.svg)

| Chat UI | Modes and models |
| :---: | :---: |
| ![Main interface](./assets/screenshots/ui_main.png) | ![Modes and models](./assets/screenshots/Modes%20and%20models.png) |
| **Deep research in progress** | **Video analysis (backend)** |
| ![Research thinking](./assets/screenshots/Research%20Thinking.png) | ![Video analysis](./assets/screenshots/Video%20analysis%20Backend%20terminal.png) |

Demo video: [assets/demo/walkthrough.mp4](./assets/demo/walkthrough.mp4)

---

## Features

- **20 task modes**: fast web search, deep research, code assistant, writing, summarizer, translator, fact checker, compare, planner, debug assistant, local knowledge (RAG), URL summarizer, multi-chat and an agent mode, among others.
- **Smart model routing**: a hybrid router (rules first, LLM fallback) picks the intent, then sends coding questions to `qwen3-coder:30b`, reasoning to `deepseek-r1:32b` and general work to `llama3.1:8b`, falling back to smaller models when free VRAM is too low (checked live with `pynvml`).
- **Web research**: DuckDuckGo search, fast fetch with Trafilatura, and a Playwright fallback for JavaScript-heavy pages. Optional Exa search with an API key.
- **Chat with your documents (RAG)**: index PDF, Word and text files; chunks are embedded with `all-MiniLM-L6-v2`, stored in a local FAISS index and reranked with a cross-encoder, and answers cite the file and page. Excel, CSV and PowerPoint files can also be read in chat.
- **Audio, video and images**: transcribes audio and YouTube or uploaded video with Whisper / Faster-Whisper (via `yt-dlp` and FFmpeg), reads images with LLaVA, and does OCR with EasyOCR.
- **Voice**: speech-to-text with Whisper and text-to-speech with Edge-TTS.
- **Document output**: generates Word, PowerPoint and PDF files, with version history and undo.
- **Answer checking**: a generate → validate → format pipeline uses `phi3:mini` to check drafts, plus a confidence score that triggers a web fallback below 0.5.
- **Intelligence HQ**: a multi-agent debate (Researcher → Critic → Synthesizer) streamed over SSE, a live canvas, a Docker code sandbox (network disabled) and a screen observer using LLaVA.
- **Rich output**: Markdown, Mermaid diagrams and code blocks rendered in the UI, with saved chats and memory.

## How it works

```mermaid
graph TD
    U((User)) --> UI[React + Vite UI]
    UI -->|REST / SSE / WebSocket| API[FastAPI backend]
    API --> R[Hybrid router<br/>intent + mode]
    R --> MS[Model selector<br/>VRAM-aware]
    MS --> O[Ollama models]
    R --> WEB[Web research<br/>DuckDuckGo · Trafilatura · Playwright]
    R --> RAG[RAG<br/>FAISS + reranker]
    R --> MM[Media<br/>Whisper · LLaVA · OCR]
    WEB --> O
    RAG --> O
    MM --> O
    O --> P[Validate with phi3:mini<br/>+ confidence check]
    P --> UI
```

## Tech stack

| Layer | Tools |
| :--- | :--- |
| LLMs | Ollama (`gemma3:4b` default, `llama3.1:8b`, `qwen3-coder:30b`, `deepseek-r1:32b`, `phi3:mini`, `llava`), `nomic-embed-text` |
| Backend | Python, FastAPI, Uvicorn, Pydantic |
| Retrieval | FAISS, sentence-transformers, cross-encoder reranker, ChromaDB (memory) |
| Web | DuckDuckGo Search, Trafilatura, BeautifulSoup, Playwright, httpx |
| Media | Whisper / Faster-Whisper, yt-dlp, FFmpeg, Edge-TTS, EasyOCR |
| Documents | PyMuPDF, pdfplumber, python-docx, openpyxl, python-pptx, ReportLab |
| Frontend | React 18, Vite, Tailwind CSS, Mermaid, Monaco Editor, React Markdown |
| Sandbox | Docker (optional) |

## Requirements

- Linux or macOS
- Python 3.10+ and Node.js 18+
- [Ollama](https://ollama.com) running locally
- FFmpeg (for audio and video)
- An NVIDIA GPU is recommended for the larger models; the model selector falls back to smaller ones if VRAM runs short
- Optional: Docker (code sandbox), Playwright browsers (`playwright install chromium`), an `EXA_API_KEY`

<!-- TODO: add the GPU and RAM you developed and tested this on. -->

## Getting started

```bash
git clone https://github.com/Ishtiyaq-sys/Local-ai-intelligence-system.git
cd Local-ai-intelligence-system

# Installs backend and frontend dependencies and pulls gemma3:4b, nomic-embed-text and llava
./setup.sh

cp backend/.env.example backend/.env
cp frontend/.env.example frontend/.env
```

Run the two parts in separate terminals:

```bash
# Terminal 1: backend on http://localhost:8000
cd backend && source venv/bin/activate && python main.py

# Terminal 2: frontend on http://localhost:5173
cd frontend && npm run dev
```

Open http://localhost:5173. API docs are at http://localhost:8000/docs.

To use the routed models, pull them too, for example `ollama pull llama3.1:8b phi3:mini`. Pull `qwen3-coder:30b` and `deepseek-r1:32b` only if your GPU can hold them.

## Configuration

`backend/.env`:

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `OLLAMA_API_URL` | `http://localhost:11434/api` | Ollama endpoint |
| `OLLAMA_MODEL` | `gemma3:4b` | Default chat model |
| `OLLAMA_EMBED_MODEL` | `nomic-embed-text:latest` | Embedding model |
| `PORT` / `HOST` | `8000` / `0.0.0.0` | Backend address |
| `ALLOWED_ORIGINS` | `http://localhost:5173,...` | Frontend origins |
| `EXA_API_KEY` | unset | Optional Exa web search |

`frontend/.env`: `VITE_API_BASE_URL` (default `http://localhost:8000`).

## Project structure

```
backend/
  main.py            FastAPI app and routers
  controller/        API routes (chat, RAG, voice, links, docs, Intelligence HQ)
  routing/           hybrid intent router and VRAM-aware model selector
  engine/            modes, research loop, model manager, prompts, validation
  services/          RAG, scraper, voice, media processing, sandbox, memory
  orchestrator/      request pipeline and task classifier
frontend/
  src/components/    chat, mode selector, RAG panel, canvas, renderers
  src/pages/         Intelligence HQ, memory, database, workspace
assets/              screenshots and demo video
setup.sh             one-step install
```

## Privacy

All language models run on your machine through Ollama, and documents stay in a local FAISS index. Web search modes do send queries to DuckDuckGo (and Exa, if you set a key).

## License

<!-- TODO: add a LICENSE file (for example MIT) to the repo, or delete this section. -->
MIT
