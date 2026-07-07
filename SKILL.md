---
name: agnes-ai
description: AgnesAI API integration guide for image and video generation. Covers endpoints, async polling, prompt engineering, rate limits, error handling, and code examples. Use when generating AI images or videos via AgnesAI's free API.
metadata:
  author: AgnesAI Community
  version: "1.0.0"
  tags: agnes, image-generation, video-generation, api, free
---

# AgnesAI API Integration Guide

Use this skill when integrating AgnesAI APIs for **image generation** and **video generation**. AgnesAI provides a free tier (RPM ≤ 20) with OpenAI-compatible endpoints.

## First: Check API Key

**Before generating images or videos, verify your API key is set:**

```bash
echo $AGNES_API_KEY
```

If empty or you see "Not authenticated" errors, see [API Key Setup](#api-key-setup) below.

## When to Use

- Generating images from text prompts (text2img)
- Editing/transforming images with reference images (img2img)
- Generating videos from text prompts (text2video)
- Animating static images into videos (image2video)
- Creating multi-image reference videos
- Keyframe animation videos
- Building production-ready integrations with AgnesAI
- Quick prototyping with free-tier API access

## Quick Reference

### Base Information

| Item | Value |
|------|-------|
| **Base URL** | `https://apihub.agnes-ai.com/v1` |
| **Auth Header** | `Authorization: Bearer YOUR_API_KEY` |
| **Free Tier** | RPM ≤ 20 |
| **Platform** | https://platform.agnes-ai.com |
| **Docs** | https://agnes-ai.com/doc/overview |

### Image Models

| Model | Best For |
|-------|----------|
| `agnes-image-2.1-flash` | **Recommended** — fast, high-quality image generation |
| `agnes-image-2.0-flash` | Legacy model, still available |

### Video Model

| Model | Best For |
|-------|----------|
| `agnes-video-v2.0` | All video generation modes |

---

## 🖼️ Image Generation

### Endpoint

```
POST /v1/images/generations
```

### Modes

| Mode | Description |
|------|-------------|
| **text2img** | Pure text prompt → image generation |
| **img2img** | Reference image + text prompt → edited/transformed image |

### Parameters

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `model` | string | ✅ | `agnes-image-2.1-flash` or `agnes-image-2.0-flash` |
| `prompt` | string | ✅ | Image description in natural language |
| `size` | string | ❌ | Output size, e.g. `"1024x768"`, `"512x512"`, `"768x1024"` |
| `seed` | int | ❌ | For reproducible results |
| `extra_body.image` | string | ❌ | Image URL for img2img mode |
| `extra_body.response_format` | string | ❌ | `"url"` (default) or `"b64_json"` |

### Quick Start: Text-to-Image

```bash
curl -s https://apihub.agnes-ai.com/v1/images/generations \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-image-2.1-flash",
    "prompt": "A luminous floating city above a misty canyon at sunrise, cinematic realism",
    "size": "1024x768"
  }'
```

### Quick Start: Image-to-Image

```bash
curl -s https://apihub.agnes-ai.com/v1/images/generations \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-image-2.1-flash",
    "prompt": "Transform this scene into a winter wonderland with snow-covered trees",
    "size": "1024x768",
    "extra_body": {
      "image": "https://example.com/original-scene.jpg"
    }
  }'
```

### Image Prompt Engineering Best Practices

1. **Use natural language, not keyword soup**: "A serene Japanese garden with cherry blossoms drifting in a gentle breeze, soft morning light filtering through branches" instead of "japanese garden, cherry blossom, 4k, masterpiece"
2. **Be specific about lighting and mood**: "Golden hour sunlight, long shadows, warm tones"
3. **Specify composition**: "Wide angle landscape", "Close-up macro shot", "Portrait with shallow depth of field"
4. **Include style references**: "Oil painting style", "Cinematic photorealistic", "Anime illustration", "Watercolor sketch"
5. **Describe actions and interactions**: "A cat reaching up to catch a butterfly, mid-motion, dynamic pose"
6. **Mention colors and textures**: "Vibrant turquoise water, rough stone texture, soft velvet fabric"

### Prompt Formula

```
[Subject] + [Action/Pose] + [Environment/Setting] + [Lighting/Mood] + [Style/Quality]
```

Example:
```
A steampunk inventor (subject) meticulously adjusting gears on a clockwork automaton (action)
in a candlelit Victorian workshop cluttered with brass instruments (environment),
warm flickering candlelight casting long shadows, dust motes dancing in amber light beams (lighting),
cinematic realism, shallow depth of field, 85mm lens (style)
```

---

## 🎬 Video Generation

### Endpoints

| Action | Method | Endpoint |
|--------|--------|----------|
| **Create task** | `POST` | `/v1/videos` |
| **Query result** | `GET` | `/agnesapi?video_id=<VIDEO_ID>` |

> ⚠️ **Critical**: Always use `video_id` to query results. Using `task_id` causes abnormal queue delays.

### Modes

| Mode | Value | Description |
|------|-------|-------------|
| **Text-to-Video** | `ti2vid` (default) | Pure text prompt → video |
| **Image-to-Video** | `ti2vid` | Single image URL + prompt → animated video |
| **Multi-Image Video** | `ti2vid` | Multiple reference images → guided video |
| **Keyframe Animation** | `keyframes` | Smooth transitions between keyframe images |

### Parameters

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `model` | string | ✅ | Fixed: `"agnes-video-v2.0"` |
| `prompt` | string | ✅ | Video description (**English recommended**) |
| `width` | int | ❌ | Video width, default `1152` |
| `height` | int | ❌ | Video height, default `768` |
| `num_frames` | int | ❌ | Frame count, ≤ 441, must satisfy `8n+1` rule |
| `frame_rate` | number | ❌ | FPS, range 1–60, default `24` |
| `seed` | int | ❌ | For reproducible results |
| `negative_prompt` | string | ❌ | What to avoid in the video |
| `mode` | string | ❌ | `"ti2vid"` (default) or `"keyframes"` |
| `image` | string/array | ❌ | Image URL or array of URLs for reference |

### Duration Guide (num_frames / frame_rate)

| Target Duration | Parameters |
|-----------------|------------|
| ~3 seconds | `num_frames: 81, frame_rate: 24` |
| ~5 seconds | `num_frames: 121, frame_rate: 24` |
| ~8 seconds | `num_frames: 201, frame_rate: 24` |
| ~10 seconds | `num_frames: 241, frame_rate: 24` |
| ~15 seconds | `num_frames: 361, frame_rate: 24` |
| ~18 seconds | `num_frames: 441, frame_rate: 24` |

> ⚠️ **num_frames must follow the `8n+1` rule**: Valid values include 81, 121, 161, 201, 241, 281, 321, 361, 401, 441.

### Async Task Lifecycle

```
queued → in_progress → completed / failed
```

### Quick Start: Text-to-Video

**Step 1 — Create the task:**

```bash
curl -s -X POST https://apihub.agnes-ai.com/v1/videos \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-video-v2.0",
    "prompt": "A cinematic shot of a cat walking gracefully along a beach at sunset, waves gently lapping at the shore, warm golden light, slow motion tracking shot",
    "height": 768,
    "width": 1152,
    "num_frames": 121,
    "frame_rate": 24
  }'
```

Response:
```json
{
  "video_id": "video_abc123def456",
  "status": "queued"
}
```

**Step 2 — Poll for result:**

```bash
curl -s 'https://apihub.agnes-ai.com/agnesapi?video_id=video_abc123def456' \
  -H "Authorization: Bearer $AGNES_API_KEY"
```

Response when ready:
```json
{
  "status": "completed",
  "remixed_from_video_id": "https://storage.agnes-ai.com/output/video_abc123.mp4"
}
```

**Step 3 — Download the video:**

```bash
curl -s -o output.mp4 "https://storage.agnes-ai.com/output/video_abc123.mp4"
```

### Quick Start: Image-to-Video

```bash
curl -s -X POST https://apihub.agnes-ai.com/v1/videos \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-video-v2.0",
    "prompt": "The character in the image comes to life, walking forward through a mystical forest, camera slowly pushes in",
    "image": "https://example.com/character-portrait.jpg",
    "height": 768,
    "width": 1152,
    "num_frames": 121,
    "frame_rate": 24
  }'
```

### Quick Start: Keyframe Animation

```bash
curl -s -X POST https://apihub.agnes-ai.com/v1/videos \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-video-v2.0",
    "prompt": "Smooth morphing transition between scenes, fluid camera movement",
    "mode": "keyframes",
    "image": [
      "https://example.com/keyframe1.jpg",
      "https://example.com/keyframe2.jpg",
      "https://example.com/keyframe3.jpg"
    ],
    "num_frames": 201,
    "frame_rate": 24
  }'
```

### Multi-Image Reference Video

```bash
curl -s -X POST https://apihub.agnes-ai.com/v1/videos \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-video-v2.0",
    "prompt": "The person from image 1 in the environment of image 2, wind blowing through hair, cinematic lighting",
    "image": [
      "https://example.com/person.jpg",
      "https://example.com/landscape.jpg"
    ],
    "num_frames": 121,
    "frame_rate": 24
  }'
```

### Video Prompt Engineering Best Practices

1. **Use English prompts**: English yields more stable results. Translate Chinese/international prompts before sending.
2. **Describe motion explicitly**: "Slow pan left", "Camera pushes in slowly", "Gentle walking motion", "Leaves drifting in wind"
3. **Include camera directions**: "Tracking shot", "Static wide shot", "Orbital camera", "Slow dolly zoom"
4. **Specify timing**: "0–3s: Opening scene with establishing shot. 3–5s: Subject enters frame from left"
5. **Use negative prompts**: `"Avoid: abrupt cuts, fast erratic motion, blur, distortion, text, watermarks"`
6. **Keep action simple**: One primary action or scene per video. Complex multi-scene narratives work better as separate generations.
7. **Match frame count to content**: Simple scenes (81–121 frames), complex action (161–241 frames), narrative (281+ frames)

---

## API Key Setup

**Required**: The `AGNES_API_KEY` environment variable must be set before using the API.

### Quick Check

```bash
echo $AGNES_API_KEY
```

### If Not Set

1. **Get a key**: Go to https://platform.agnes-ai.com → Register/Login → Navigate to API Keys section → Create a new key
2. **Set in current session**:
   ```bash
   export AGNES_API_KEY="sk-your-key-here"
   ```
3. **Save to `.env`** (recommended for persistence):
   ```bash
   echo 'AGNES_API_KEY=sk-your-key-here' >> .env
   echo '.env' >> .gitignore  # Don't commit secrets
   ```

See [references/api-key-setup.md](references/api-key-setup.md) for detailed setup instructions.

---

## Authentication

All requests use Bearer token authentication:

```bash
Authorization: Bearer YOUR_API_KEY
```

---

## Basic Request Flow

### Image (Synchronous)
```
1. POST /v1/images/generations
   └─> Response: { "data": [{ "url": "..." }] }

2. Download image from URL immediately
```

### Video (Asynchronous)
```
1. POST /v1/videos
   └─> Response: { "video_id": "...", "status": "queued" }

2. GET /agnesapi?video_id=... (repeat until complete)
   └─> Response: { "status": "in_progress" } → poll again
   └─> Response: { "status": "completed", "remixed_from_video_id": "..." }

3. Download video from remixed_from_video_id URL
```

### Polling Pattern (Video)

```bash
VIDEO_ID="video_abc123"

while true; do
  RESPONSE=$(curl -s "https://apihub.agnes-ai.com/agnesapi?video_id=$VIDEO_ID" \
    -H "Authorization: Bearer $AGNES_API_KEY")
  
  STATUS=$(echo "$RESPONSE" | jq -r '.status')
  
  if [ "$STATUS" = "completed" ]; then
    VIDEO_URL=$(echo "$RESPONSE" | jq -r '.remixed_from_video_id')
    echo "Done! Downloading from: $VIDEO_URL"
    curl -s -o output.mp4 "$VIDEO_URL"
    break
  elif [ "$STATUS" = "failed" ]; then
    echo "Generation failed: $(echo "$RESPONSE" | jq -r '.error')"
    break
  else
    echo "Status: $STATUS — waiting 10s..."
    sleep 10
  fi
done
```

---

## Rate Limits

| Tier | Limit |
|------|-------|
| **Free** | 20 requests per minute (RPM) |

> If you exceed the rate limit, the API returns HTTP 429. Implement exponential backoff: wait 5s, then 10s, then 20s before retrying.

---

## Error Handling

| Status | Meaning | Action |
|--------|---------|--------|
| `200` | Success | Process response normally |
| `400` | Bad request | Check parameters — invalid `num_frames`, missing required fields |
| `401` | Unauthorized | Verify `AGNES_API_KEY` is set and valid |
| `429` | Rate limited | Back off and retry with increasing delays |
| `500` | Server error | Retry with exponential backoff (5s → 10s → 20s) |

See [references/error-handling.md](references/error-handling.md) for detailed error recovery strategies.

---

## Critical Reminders

1. **Video query must use `video_id`**: `GET /agnesapi?video_id=<ID>`. Using `task_id` causes abnormal queue delays.
2. **Video prompts should be in English**: For Chinese/international prompts, translate to English first for more stable results.
3. **`num_frames` must satisfy `8n+1`**: Valid: 81, 121, 161, 201, 241, 281, 321, 361, 401, 441. Invalid values cause errors.
4. **Videos are asynchronous**: Create task → get `video_id` → poll for result → download.
5. **Images are synchronous**: Request returns image URL directly.
6. **Download results promptly**: Storage URLs may expire after some time.
7. **RPM ≤ 20 on free tier**: Space out requests or implement rate limiting.

---

## References

- [references/api-key-setup.md](references/api-key-setup.md) — API key creation and configuration
- [references/endpoints.md](references/endpoints.md) — Complete endpoint documentation
- [references/polling-patterns.md](references/polling-patterns.md) — Async polling implementation patterns
- [references/rate-limiting.md](references/rate-limiting.md) — Rate limit handling strategies
- [references/error-handling.md](references/error-handling.md) — Error codes and recovery

### Code Examples

- [references/code-examples/curl-examples.sh](references/code-examples/curl-examples.sh) — **cURL examples (recommended)**
- [references/code-examples/python-client.py](references/code-examples/python-client.py) — Python client
- [references/code-examples/typescript-client.ts](references/code-examples/typescript-client.ts) — TypeScript client
