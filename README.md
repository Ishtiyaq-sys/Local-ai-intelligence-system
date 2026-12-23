# RouteMind

**A self-hosted, multimodal AI research assistant that sends every question to the right local model.**

RouteMind runs entirely on models you host with [Ollama](https://ollama.com). It classifies each request, picks a model that fits the task and the hardware you have, and then answers through one of 20 task modes: quick chat, multi-hop web research, questions over your own documents, code help, or analysis of audio, video, images and links. A React interface sits on top of a FastAPI backend.

![Python](https://img.shields.io/badge/Python-3.10+-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-backend-009688?logo=fastapi&logoColor=white)
![React](https://img.shields.io/badge/React-18-61DAFB?logo=react&logoColor=black)
![Vite](https://img.shields.io/badge/Vite-5-646CFF?logo=vite&logoColor=white)
![Ollama](https://img.shields.io/badge/LLMs-Ollama-000000)
![FAISS](https://img.shields.io/badge/Vector%20search-FAISS-0467DF)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

---

## Contents

- [Screenshots](#screenshots)
- [Highlights](#highlights)
- [Architecture](#architecture)
- [Model routing](#model-routing)
- [Task modes](#task-modes)
- [Deep research loop](#deep-research-loop)
- [Document Q&A (RAG)](#document-qa-rag)
- [Multimodal input and voice](#multimodal-input-and-voice)
- [Answer quality checks](#answer-quality-checks)
- [Intelligence HQ](#intelligence-hq)
- [Tech stack](#tech-stack)
- [API reference](#api-reference)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [Project structure](#project-structure)
- [Testing](#testing)
- [Limitations and roadmap](#limitations-and-roadmap)

---

## Screenshots

| Chat interface | Modes and model picker |
| :---: | :---: |
| ![Main interface](./assets/screenshots/ui_main.png) | ![Modes and models](./assets/screenshots/Modes%20and%20models.png) |
| **Deep research, showing each step** | **Video analysis in the backend** |
| ![Research thinking](./assets/screenshots/Research%20Thinking.png) | ![Video analysis](./assets/screenshots/Video%20analysis%20Backend%20terminal.png) |
| **Model status** | **Backend logs while a model runs** |
| ![Model status](./assets/screenshots/model_status.png) | ![Backend logs](./assets/screenshots/Logs%20of%20backend%20when%20running%20model.png) |

Demo video: [assets/demo/walkthrough.mp4](./assets/demo/walkthrough.mp4)

---

## Highlights

- **Task-aware routing.** A small, fast model labels each question as coding, reasoning, vision or general, and RouteMind picks the best matching model from the ones you have pulled in Ollama.
- **Hardware-aware.** It reads free GPU memory (NVML, or `nvidia-smi` as a fallback) and system RAM, steps down to a smaller model tier when memory is short, and refuses heavy jobs when RAM falls below a safe limit.
- **Multi-hop web research.** A Director / Judge loop plans searches, scrapes sources and stops once it has enough evidence, for up to three rounds.
- **Private document Q&A.** Local embeddings, a FAISS index and a cross-encoder reranker, with answers that cite the file and page.
- **Multimodal.** Audio and video transcription with Whisper, YouTube support through `yt-dlp`, image understanding with LLaVA, and OCR with EasyOCR.
- **Live, transparent output.** Responses stream to the UI with each reasoning step shown, and render Markdown, Mermaid diagrams and code.
- **Sandboxed code execution.** Python, JavaScript and shell run in throwaway Docker containers with networking turned off.

---

## Architecture

```mermaid
flowchart TD
    U((User)) --> UI["React + Vite UI<br/>chat · memory · workspace · Intelligence HQ"]
    UI -->|"REST · SSE streaming · WebSocket"| API[FastAPI backend]

    API --> HR["Hybrid router<br/>rules first, then LLM"]
    HR --> MM["Model manager<br/>specialty + tier selection"]
    MM --> MS["Resource guard<br/>VRAM / RAM checks"]
    MS --> OL[(Ollama models)]

    HR --> MODES["20 task modes"]
    MODES --> RES["Deep research loop<br/>Director → scrape → Judge"]
    MODES --> RAG["RAG pipeline<br/>chunk → embed → FAISS → rerank"]
    MODES --> MED["Media pipeline<br/>Whisper · yt-dlp · LLaVA · OCR"]
    MODES --> HQ["Intelligence HQ<br/>debate · canvas · sandbox · observer"]

    RES --> WEB["Web<br/>DuckDuckGo · Trafilatura · Playwright · Exa (optional)"]
    RES --> OL
    RAG --> OL
    MED --> OL
    HQ --> OL

    OL --> QC["Quality checks<br/>phi3:mini validation · confidence score"]
    QC -->|streamed tokens and steps| UI
```

### What happens to a request

1. **The UI sends the message** with the chosen mode, any files or links, and chat history (`POST /chat_stream`).
2. **The hybrid router decides the intent.** Explicit tags win first (`@rag`, `@doc`, `@memory` for documents; `@web`, `@search` for the web), then code patterns such as `def`, `import`, `traceback` or `pip install`, then simple greetings. Anything unclear falls back to an LLM decision.
3. **The model manager picks a model** from what Ollama actually has installed (it reads Ollama's model list at startup), as described in [Model routing](#model-routing).
4. **The mode runs**: web research, RAG retrieval, media processing or a direct answer. Web results and saved memory can be fetched in parallel.
5. **The answer is checked and streamed** back token by token, along with the steps taken, then saved to the chat history.

---

## Model routing

Routing happens in two layers.

**1. Specialty routing.** A low-tier model (for example `gemma3:1b`) reads the question and labels it. RouteMind then searches your installed models in this order:

| Label | Preferred model | Fallback |
| :--- | :--- | :--- |
| Vision (image attached) | `gemma3` (high or medium tier) | `llava` |
| Coding | ultra-tier `qwen` model (e.g. `qwen3-coder:30b`) | any high-tier `coder` model |
| Reasoning | ultra-tier `deepseek` model (e.g. `deepseek-r1:32b`) | `gemma3:12b` |
| Research | `llama3.1` (high tier) | tier search below |

For plain chat in auto or fast mode, a quick complexity check sends simple questions straight to the small model, so easy turns stay fast.

**2. Tier search.** Each mode asks for a tier (for example `code`, `debug` and `deep` ask for ultra; `summarize`, `translate` and `chat` ask for medium). Automatic picks are capped at the high tier to avoid running out of memory, and RouteMind walks down the tiers until it finds a model you have installed.

| Tier | Models it looks for |
| :--- | :--- |
| Ultra | `qwen3-coder:30b`, `deepseek-r1:32b`, `llama3.1:70b`, `gemma3:27b` |
| High | `qwen3:14b`, `llama3.1:8b`, `gemma3:12b`, `llava`, `qwen3-coder:7b` |
| Medium | `gemma3:4b`, `llama3:8b`, `phi3:3.8b` |
| Low | `gemma3:1b`, `llama3:1b`, `tinyllama` |

70B and 27B models are never picked automatically; you choose them by hand in the UI.

**Resource guard.** In the modular pipeline (`POST /api/v1/chat`), a resource guard checks free VRAM before loading a model and steps down a tier until it fits (about 20 GB for ultra, 10 GB high, 6 GB medium, 3 GB low). With no GPU detected it uses the low tier on CPU, and it blocks heavy tasks when free RAM drops under 2 GB. Models can also be preloaded into VRAM or unloaded on demand (`POST /models/unload`).

---

## Task modes

| Mode | What it does |
| :--- | :--- |
| ⚡ Fast Web Search | Quick answers from the top live web results |
| 🔍 Deep Research | Multi-step search, filtering and verification into a structured report |
| 💻 Code Assistant | Writes, fixes and explains code using coding models |
| ✍️ Writing Assistant | Essays, reports and other structured writing |
| 💬 General Chat | Everyday conversation and brainstorming |
| 🧾 Summarizer | Condenses long text into key points |
| 🌍 Translator | Translates while keeping meaning and tone |
| 📂 Local Knowledge | Answers from your uploaded documents (RAG) |
| 🧠 Query Optimizer | Rewrites vague questions into precise search queries |
| 🔎 Source Finder | Returns relevant links only, without summaries |
| 📊 Compare | Side-by-side comparison of two things |
| 🧠 Explain | Explains a concept clearly |
| 🧾 Fact Checker | Checks claims against evidence |
| 📚 Learning Mode | Structured study notes |
| 🧠 Planner | Step-by-step plans |
| 🧪 Debug Assistant | Analyses errors and logs |
| 🧠 Memory Insight | Draws on past conversations |
| 🔗 URL Summarizer | Summarizes a web page |
| 🤖 Multi-Chat | Long chats with automatic summarization of history |
| 🤖 Agent | Tool-using assistant (in progress, see [roadmap](#limitations-and-roadmap)) |

---

## Deep research loop

Deep Research uses two roles played by the selected model:

1. **Director** reads the question (and, after the first round, a summary of what has been found) and writes up to three focused search queries.
2. **Search and scrape.** Results are scored, up to four new URLs per round are fetched, and the main text is extracted. Each source is trimmed so the context fits in memory.
3. **Judge** reviews the gathered material and answers `COMPLETE` if it has enough concrete facts, or `INCOMPLETE` if there are gaps or conflicts.
4. The loop repeats for **up to three rounds**, and stops early when the Judge is satisfied or no new sources turn up. The final answer is written from the collected, source-labelled context.

Fetching uses a fast path (`httpx` + Trafilatura) first and falls back to headless Chromium (Playwright) for JavaScript-heavy pages, with up to five browser tabs at once.

---

## Document Q&A (RAG)

| Step | How it works |
| :--- | :--- |
| Load | PDF (pdfplumber), Word (python-docx) and text files |
| Chunk | 400-word chunks with a 48-word overlap, keeping the file name and page |
| Embed | `all-MiniLM-L6-v2` (sentence-transformers), run in a worker thread |
| Store | FAISS `IndexFlatL2`, saved to disk with JSON metadata |
| Retrieve | Top 5 chunks by similarity; RAG turns on automatically when the best match scores 0.55 or more |
| Rerank | Cross-encoder reranker keeps the best 4 (falls back to keyword-overlap scoring) |
| Answer | Prompt asks the model to cite sources as `filename (Page X)` |

Excel, CSV and PowerPoint files can also be read directly in chat. Separately, a long-term memory pool stores past insights with Ollama embeddings (`nomic-embed-text`) and searches them by cosine similarity.

---

## Multimodal input and voice

- **Links:** paste a URL and RouteMind detects the type (web page, YouTube, audio, image or document) and processes it.
- **Video:** tries the YouTube transcript first, then downloads the audio with `yt-dlp` and transcribes it with Faster-Whisper; it can also search inside a transcript for the part that answers your question.
- **Audio:** Faster-Whisper (`small`, on GPU when available) or OpenAI Whisper.
- **Images:** described by a vision model (LLaVA or a vision-capable Gemma 3), with EasyOCR for text inside images.
- **Voice:** speech-to-text with Whisper (`POST /voice/stt`) and text-to-speech with Microsoft Edge neural voices (`GET /voice/tts`).
- **Document output:** generates Word, PowerPoint and PDF files, with saved versions and undo.

---

## Answer quality checks

- **Generate → validate → format.** A draft answer is reviewed by `phi3:mini` before formatting.
- **Confidence score.** `phi3:mini` scores the answer; below 0.5, RouteMind can fall back to a web search.
- **Clarifying questions.** When a request is too vague, the pipeline can stop and ask for details instead of guessing.

---

## Intelligence HQ

A separate workspace in the UI with five tools:

| Tool | What it does |
| :--- | :--- |
| Neural memory | Semantic search over saved knowledge (FAISS, with keyword fallback) and topic clusters |
| Debate engine | Researcher → Critic → Synthesizer, each stage streamed live over SSE; each role can use a different model |
| Live canvas | Save, load and list documents on the server |
| Code sandbox | Runs Python (`python:3.11-slim`), JavaScript (`node:20-slim`) or shell (`alpine`) in Docker with `--network=none` and a timeout |
| Screen observer | Sends a screenshot to a vision model to describe or annotate it, and chat about it |

---

## Tech stack

| Area | Technology | Used for |
| :--- | :--- | :--- |
| Model runtime | Ollama | Running every LLM, vision and embedding model locally |
| LLMs | Gemma 3 (1B / 4B / 12B), Llama 3.1 8B, Qwen3 / Qwen3-Coder, DeepSeek-R1, Phi-3 Mini, LLaVA | Routing, chat, coding, reasoning, validation, vision |
| Backend | FastAPI, Uvicorn, Pydantic, pydantic-settings | Async API, SSE streaming, WebSocket, settings |
| HTTP | httpx, requests | Calls to Ollama and web fetching |
| Embeddings | sentence-transformers (`all-MiniLM-L6-v2`), `nomic-embed-text` | Document chunks and memory pool |
| Vector search | FAISS (`faiss-cpu`) | Local similarity search |
| Reranking | `rerankers` cross-encoder | Reordering retrieved chunks |
| Web search | DuckDuckGo Search, Exa (optional) | Finding sources |
| Scraping | Trafilatura, BeautifulSoup4, Playwright | Clean text extraction, JavaScript pages |
| Speech | OpenAI Whisper, Faster-Whisper, Edge-TTS | Speech-to-text and text-to-speech |
| Media | yt-dlp, FFmpeg, pydub | Downloading and slicing audio and video |
| Vision / OCR | LLaVA, EasyOCR | Image understanding, text in images |
| Documents | pdfplumber, PyMuPDF, python-docx, openpyxl, python-pptx, ReportLab | Reading and generating files |
| System | pynvml, psutil, watchdog | GPU and RAM monitoring, file watching |
| Sandbox | Docker (Python SDK and CLI) | Isolated code execution |
| Frontend | React 18, Vite 5 | Single-page app |
| UI | Tailwind CSS, lucide-react | Styling and icons |
| Rendering | react-markdown, remark-gfm, Mermaid, Monaco Editor, react-syntax-highlighter | Markdown, diagrams and code |
| API client | Axios, Fetch streaming | Talking to the backend |

---

## API reference

Interactive docs are served at `http://localhost:8000/docs` once the backend is running. The main groups:

| Group | Endpoints |
| :--- | :--- |
| Chat | `POST /chat_stream` (streaming), `POST /chat`, `POST /api/v1/chat` (modular pipeline) |
| Chats | `GET /chats`, `POST /chats`, `GET /chats/{id}`, `POST /chats/{id}/sync` |
| Models | `GET /models`, `POST /models/unload` |
| Memory | `GET /memory`, `GET /memory/search`, `POST /memory`, `GET /database/stats` |
| RAG | `POST /rag/upload`, `GET /rag/files`, `POST /rag/query`, `POST /rag/speculate` |
| Links and files | `POST /link/process`, `POST /link/upload` |
| Voice | `POST /voice/stt`, `GET /voice/tts`, `GET /voice/voices` |
| Documents | `GET /doc/versions/{chat_id}`, `GET /doc/versions/{chat_id}/{version_id}`, `POST /doc/versions/{chat_id}/undo` |
| Workspace | `GET /workspace/files`, `GET /workspace/files/{name}`, `POST /workspace/files/{name}` |
| Execution | `POST /execute` |
| Indexing | `POST /api/v1/index/deep` (background workspace index) |
| Intelligence HQ | `/intelligence/status`, `/intelligence/memory/*`, `/intelligence/debate/*`, `/intelligence/canvas/*`, `/intelligence/sandbox/*`, `/intelligence/observer/*` |
| Monitoring | `GET /ui` (server-rendered hardware and trace dashboard) |

---

## Getting started

### Requirements

- Python 3.10+ and Node.js 18+
- [Ollama](https://ollama.com) installed and running
- FFmpeg (audio and video)
- An NVIDIA GPU is recommended for 8B+ models; without one, RouteMind uses small models on CPU
- Optional: Docker (code sandbox), Playwright's Chromium (JavaScript pages), an Exa API key

<!-- TODO: add the GPU, VRAM and RAM you developed and tested RouteMind on. -->

### Linux

```bash
sudo apt install ffmpeg            # Debian / Ubuntu
curl -fsSL https://ollama.com/install.sh | sh

git clone https://github.com/Ishtiyaq-sys/RouteMind.git
cd RouteMind
./setup.sh                          # venv, pip and npm installs, .env files, pulls gemma3:4b, nomic-embed-text, llava
```

### macOS

```bash
brew install ffmpeg node python@3.11
brew install --cask ollama          # or download from ollama.com

git clone https://github.com/Ishtiyaq-sys/RouteMind.git
cd RouteMind
./setup.sh
```

### Windows

`setup.sh` is a Bash script, so the simplest route is WSL2 with the Linux steps. Ollama also has a native Windows installer.

### Optional extras

Some features use packages that are not yet in `requirements.txt`:

```bash
cd backend && source venv/bin/activate
pip install faster-whisper playwright exa-py docker easyocr pydub watchdog rerankers torch
playwright install chromium
```

### Models

`setup.sh` pulls the defaults. For the full routing experience, also pull what your GPU can hold:

```bash
ollama pull gemma3:1b      # fast router and complexity check
ollama pull phi3:mini      # answer validation
ollama pull llama3.1:8b    # research and general fallback
ollama pull gemma3:12b     # reasoning fallback, vision
ollama pull qwen3-coder:30b deepseek-r1:32b   # only with ~20 GB+ VRAM
```

### Run

`setup.sh` creates `backend/.env` and `frontend/.env` from the examples if they don't exist yet.

```bash
# Terminal 1: backend on http://localhost:8000
cd backend && source venv/bin/activate && python main.py

# Terminal 2: frontend on http://localhost:5173
cd frontend && npm run dev
```

---

## Configuration

`backend/.env`

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `OLLAMA_API_URL` | `http://localhost:11434/api` | Ollama endpoint |
| `OLLAMA_MODEL` | `gemma3:4b` | Default chat model |
| `OLLAMA_EMBED_MODEL` | `nomic-embed-text:latest` | Embedding model for memory |
| `HOST` / `PORT` | `0.0.0.0` / `8000` | Backend address |
| `ALLOWED_ORIGINS` | `http://localhost:5173,http://127.0.0.1:5173` | Frontend origins |
| `WORKSPACE_DIR` | `workspace` | Folder for workspace files |
| `EXA_API_KEY` | not set | Turns on Exa neural search |

`frontend/.env`

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `VITE_API_BASE_URL` | `http://localhost:8000` | Backend URL |

Further settings (model tiers, RAM and VRAM limits, search depth, timeouts) live in `backend/core/config.py` and `backend/engine/config.py`.

---

## Project structure

```
RouteMind/
├── backend/
│   ├── main.py              FastAPI app, middleware and routers
│   ├── controller/          API routes: chat, RAG, voice, links, docs, workspace, Intelligence HQ
│   ├── core/                settings, logging and middleware
│   ├── routing/             hybrid intent router and VRAM-aware model selector
│   ├── engine/              modes, research loop, model manager, prompts, validation, formatting
│   ├── orchestrator/        modular request pipeline and task classifier
│   ├── memory/              chat history, memory pool, FAISS store, embeddings
│   ├── services/
│   │   ├── rag/             loader, chunker, embedder, store, retriever, reranker
│   │   ├── scraper/         fast fetch, Playwright scraping, search
│   │   ├── link_processor/  web, video, audio, image and document handlers
│   │   ├── intelligence/    audio, OCR, graph and format engines
│   │   ├── voice/           speech-to-text and text-to-speech
│   │   ├── sandbox/         Docker code execution
│   │   └── ...              confidence, execution, universal file handling
│   ├── tools/               document generation (Word, PowerPoint, PDF)
│   ├── ui/                  server-rendered monitoring dashboard
│   └── tests/               feature test scripts
├── frontend/
│   └── src/
│       ├── components/      chat, input, mode selector, RAG panel, canvas, renderers
│       ├── pages/           Intelligence HQ, memory, database, workspace
│       ├── constants/       mode definitions
│       └── services/        API helpers
├── tests/                   routing checks
├── assets/                  screenshots and demo video
└── setup.sh                 one-step install
```

---

## Testing

With Ollama running, check that the router sends sample coding, reasoning, research and chat questions to the expected specialty:

```bash
python tests/test_routing_logic.py
```

Feature scripts for document handling, deep URL processing, intent detection and middleware are in `backend/tests/`.

---

## Limitations and roadmap

- **Agent mode** is wired into the UI but currently returns a placeholder; a full tool-using agent is planned.
- **Streaming voice** over WebSocket is a placeholder; file-based speech-to-text and text-to-speech work today.
- `requirements.txt` does not yet list every optional package (see [Optional extras](#optional-extras)).
- CORS is open to all origins for local use; restrict it before exposing the server on a network.
- Developed for Linux and macOS; Windows is untested outside WSL2.

## Privacy

All language, vision and embedding models run on your own machine, and documents stay in a local index. Web modes send search queries to DuckDuckGo (and to Exa, if you set a key) and fetch the pages they find.

## Author

Built by **Ishtiyaq Ansari** ([Ishtiyaq-sys](https://github.com/Ishtiyaq-sys) on GitHub).

## License

Released under the [MIT License](./LICENSE).
