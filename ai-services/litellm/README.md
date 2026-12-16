# LiteLLM

Proxy and routing layer for LLMs and speech/voice services in the cluster.

## Setup & Prerequisites

### 1. Gemini Secret
LiteLLM connects to Google Gemini (e.g. Gemini 3.7 Flash and Gemini 3.8 Flash) using the `GEMINI_API_KEY` environment variable mounted from the `gemini-secret` Kubernetes Secret in the `litellm` namespace.

To create the secret directly:
```bash
kubectl create secret generic gemini-secret -n litellm \
  --from-literal=GEMINI_API_KEY=<YOUR_GEMINI_API_KEY>
```

Or in PowerShell:
```powershell
kubectl create secret generic gemini-secret -n litellm --from-literal=GEMINI_API_KEY="<YOUR_GEMINI_API_KEY>"
```

#### Migrating from an Existing Secret (e.g. Hermes)
If you previously had a secret named `hermes-gemini-secret` in the `hermes` namespace:
```powershell
$apiKey = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String((kubectl get secret hermes-gemini-secret -n hermes -o jsonpath="{.data.GEMINI_API_KEY}")))
kubectl create secret generic gemini-secret -n litellm --from-literal=GEMINI_API_KEY=$apiKey

# Optional: Remove old secret from hermes namespace
kubectl delete secret hermes-gemini-secret -n hermes
```

### 2. OpenAI Secret
LiteLLM connects to OpenAI (e.g. GPT-6 Luna and GPT-6 Sol) using the `OPENAI_API_KEY` environment variable mounted from the `openai-secret` Kubernetes Secret in the `litellm` namespace.

To create the secret in PowerShell:
```powershell
kubectl create secret generic openai-secret -n litellm --from-literal=OPENAI_API_KEY="<YOUR_OPENAI_API_KEY>"
```

Or in Bash:
```bash
kubectl create secret generic openai-secret -n litellm \
  --from-literal=OPENAI_API_KEY=<YOUR_OPENAI_API_KEY>
```

## Available Models

- **OpenAI**: `gpt-6-luna` (alias `luna` - cheapest, $0.10/M in, $0.50/M out), `gpt-6-sol` (alias `sol`)
- **Gemini**: `gemini-3.7-flash` (alias `gemini-3.7`), `gemini-3.8-flash` (alias `gemini-3.8`), `gemini-4-hydrogen` (alias `gemini-hydrogen`)
- **Local LLMs**: `qwen4-35b-a3b`, `tensormmu-qwen4-35b-a3b`, `gemma-4-26b-a4b`, `tensormmu-gemma4-26b-a4b`, `assistant-e3b`, `gemma-4-E4B`, `tensormmu-gemma4-e4b`
- **Speech-to-Text**: `faster-whisper`
- **Text-to-Speech**: `kokoro`
- **Image Generation**: `sana-sprint-0.6b` (alias `sana-sprint`)
- **Routing Groups**: `agent`, `vision`, `assistant`, `code`, `stt`, `tts`, `image`
