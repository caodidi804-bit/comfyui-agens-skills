#!/usr/bin/env bash
# =============================================================================
# AgnesAI Helper Script — Image & Video Generation
# =============================================================================
# A unified CLI for the AgnesAI API. Handles both image and video generation
# with proper polling, error handling, and output management.
#
# Prerequisites:
#   export AGNES_API_KEY="sk-your-key-here"
#
# Usage:
#   bash agnes-ai.sh image "A cyberpunk city at night" -o city.png -s 1024x768
#   bash agnes-ai.sh video "A drone shot of a beach at sunset" -o beach.mp4 -n 121
#   bash agnes-ai.sh i2i "Make it winter" -r https://example.com/scene.jpg -o winter.png
#   bash agnes-ai.sh i2v "Hero walking" -r https://example.com/hero.jpg -o walk.mp4
#   bash agnes-ai.sh keyframes "Smooth morph" -r url1,url2,url3 -o morph.mp4
#   bash agnes-ai.sh status <video_id>
#   bash agnes-ai.sh download <video_id> -o output.mp4
# =============================================================================

set -euo pipefail

# --- Configuration ---
AGNES_BASE="${AGNES_BASE:-https://apihub.agnes-ai.com/v1}"
AGNES_API_KEY="${AGNES_API_KEY:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# --- Help ---
show_help() {
  cat << 'EOF'
╔══════════════════════════════════════════════════════════════╗
║           AgnesAI Helper — Image & Video Generation          ║
╚══════════════════════════════════════════════════════════════╝

USAGE:
  bash agnes-ai.sh <command> [options]

COMMANDS:
  image     Generate an image from a text prompt (text2img)
  i2i       Edit an image using a reference image + prompt (img2img)
  video     Generate a video from a text prompt (text2video)
  i2v       Generate a video from a reference image + prompt
  keyframes Generate a video from keyframe images
  status    Check the status of a video generation task
  download  Download a completed video by video_id

IMAGE OPTIONS:
  -p, --prompt <text>     Image description (required)
  -o, --output <path>     Output file path (default: output.png)
  -s, --size <WxH>        Image size (default: 1024x768)
  -m, --model <name>      Model to use (default: agnes-image-2.1-flash)
  -r, --reference <url>   Reference image URL (for i2i mode)
  --seed <int>            Seed for reproducible results

VIDEO OPTIONS:
  -p, --prompt <text>     Video description (required)
  -o, --output <path>     Output file path (default: output.mp4)
  -n, --frames <int>      Number of frames, must satisfy 8n+1 (default: 121)
  -w, --width <int>       Video width (default: 1152)
  -h, --height <int>      Video height (default: 768)
  -f, --fps <num>         Frames per second (default: 24)
  -r, --reference <url>   Reference image URL(s), comma-separated for multiple
  --mode <mode>           Video mode: ti2vid (default) or keyframes
  --negative <text>       Negative prompt
  --seed <int>            Seed for reproducible results

STATUS / DOWNLOAD:
  <video_id>              The video_id from a prior video creation

EXAMPLES:
  # Generate an image
  bash agnes-ai.sh image -p "A dragon over a castle at sunrise"

  # Generate an image with specific size
  bash agnes-ai.sh image -p "A forest spirit" -s 768x1024 -o spirit.png

  # Edit an image (img2img)
  bash agnes-ai.sh i2i -p "Transform to winter" -r https://example.com/summer.jpg

  # Generate a video (~5 seconds)
  bash agnes-ai.sh video -p "A cat walking on the beach at sunset" -n 121

  # Image-to-video
  bash agnes-ai.sh i2v -p "Character comes to life" -r https://example.com/hero.jpg

  # Keyframe animation
  bash agnes-ai.sh keyframes -p "Style morph" -r "url1.jpg,url2.jpg,url3.jpg"

  # Check video status
  bash agnes-ai.sh status video_abc123

  # Download a completed video
  bash agnes-ai.sh download video_abc123 -o my_video.mp4

ENVIRONMENT:
  AGNES_API_KEY    Required. Get yours at https://platform.agnes-ai.com
  AGNES_BASE       Optional. API base URL (default: https://apihub.agnes-ai.com/v1)
EOF
}

# --- Logging ---
info()  { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
err()   { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# --- Validate API Key ---
check_api_key() {
  if [ -z "$AGNES_API_KEY" ]; then
    err "AGNES_API_KEY is not set."
    echo ""
    echo "  Get your API key at: https://platform.agnes-ai.com"
    echo "  Then run: export AGNES_API_KEY=\"sk-your-key-here\""
    echo ""
    exit 1
  fi
}

# --- API Call Helper ---
api_call() {
  local method="$1"
  local url="$2"
  local data="${3:-}"
  local max_retries=3
  local retry=0

  while [ $retry -lt $max_retries ]; do
    local response http_code

    if [ -n "$data" ]; then
      response=$(curl -s -w "\n%{http_code}" -X "$method" "$url" \
        -H "Authorization: Bearer ${AGNES_API_KEY}" \
        -H "Content-Type: application/json" \
        -d "$data" 2>&1)
    else
      response=$(curl -s -w "\n%{http_code}" -X "$method" "$url" \
        -H "Authorization: Bearer ${AGNES_API_KEY}" 2>&1)
    fi

    http_code=$(echo "$response" | tail -1)
    local body
    body=$(echo "$response" | sed '$d')

    case "$http_code" in
      200|201)
        echo "$body"
        return 0
        ;;
      400)
        err "Bad Request: $body"
        return 1
        ;;
      401)
        err "Unauthorized — check your AGNES_API_KEY"
        return 1
        ;;
      429)
        retry=$((retry + 1))
        if [ $retry -lt $max_retries ]; then
          local delay=$((5 * (2 ** retry)))
          warn "Rate limited — retrying in ${delay}s (attempt $((retry + 1))/${max_retries})"
          sleep $delay
        fi
        ;;
      500|502|503)
        retry=$((retry + 1))
        if [ $retry -lt $max_retries ]; then
          local delay=$((5 * (2 ** retry)))
          warn "Server error ($http_code) — retrying in ${delay}s"
          sleep $delay
        fi
        ;;
      *)
        err "Unexpected response (HTTP $http_code): $body"
        return 1
        ;;
    esac
  done

  err "Max retries exceeded"
  return 1
}

# --- Image Generation ---
cmd_image() {
  local prompt="" output="output.png" size="1024x768" model="agnes-image-2.1-flash"
  local reference="" seed=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--prompt) prompt="$2"; shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      -s|--size) size="$2"; shift 2 ;;
      -m|--model) model="$2"; shift 2 ;;
      -r|--reference) reference="$2"; shift 2 ;;
      --seed) seed="$2"; shift 2 ;;
      *) err "Unknown option: $1"; return 1 ;;
    esac
  done

  [ -z "$prompt" ] && { err "--prompt is required"; return 1; }

  info "Generating image: ${prompt:0:60}..."

  local body
  body=$(jq -n \
    --arg model "$model" \
    --arg prompt "$prompt" \
    --arg size "$size" \
    '{model: $model, prompt: $prompt, size: $size}')

  # Add seed if provided
  if [ -n "$seed" ]; then
    body=$(echo "$body" | jq --argjson seed "$seed" '. + {seed: $seed}')
  fi

  # Add reference image for i2i mode
  if [ -n "$reference" ]; then
    body=$(echo "$body" | jq --arg url "$reference" '. + {extra_body: {image: $url}}')
  fi

  local response
  response=$(api_call "POST" "${AGNES_BASE}/images/generations" "$body") || return 1

  local image_url
  image_url=$(echo "$response" | jq -r '.data[0].url')

  if [ -z "$image_url" ] || [ "$image_url" = "null" ]; then
    err "No image URL in response: $response"
    return 1
  fi

  info "Downloading image..."
  curl -s -o "$output" "$image_url"
  ok "Image saved to: $output"
  echo "   Prompt: ${prompt:0:80}"
  echo "   Size: $size"
}

# --- Image-to-Image ---
cmd_i2i() {
  local prompt="" output="output.png" size="1024x768" reference=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--prompt) prompt="$2"; shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      -s|--size) size="$2"; shift 2 ;;
      -r|--reference) reference="$2"; shift 2 ;;
      *) err "Unknown option: $1"; return 1 ;;
    esac
  done

  [ -z "$prompt" ] && { err "--prompt is required"; return 1; }
  [ -z "$reference" ] && { err "--reference <url> is required for i2i mode"; return 1; }

  info "Editing image with reference..."
  cmd_image -p "$prompt" -o "$output" -s "$size" -r "$reference"
}

# --- Video Creation (shared logic) ---
create_video_task() {
  local prompt="$1"
  local num_frames="$2"
  local width="$3"
  local height="$4"
  local fps="$5"
  local mode="${6:-ti2vid}"
  local reference="${7:-}"
  local negative="${8:-}"
  local seed="${9:-}"

  local body
  body=$(jq -n \
    --arg model "agnes-video-v2.0" \
    --arg prompt "$prompt" \
    --argjson num_frames "$num_frames" \
    --argjson width "$width" \
    --argjson height "$height" \
    --argjson fps "$fps" \
    --arg mode "$mode" \
    '{model: $model, prompt: $prompt, num_frames: $num_frames,
      width: $width, height: $height, frame_rate: $fps, mode: $mode}')

  if [ -n "$seed" ]; then
    body=$(echo "$body" | jq --argjson seed "$seed" '. + {seed: $seed}')
  fi

  if [ -n "$negative" ]; then
    body=$(echo "$body" | jq --arg np "$negative" '. + {negative_prompt: $np}')
  fi

  if [ -n "$reference" ]; then
    # Check if it's a comma-separated list (multiple URLs)
    if echo "$reference" | grep -q ','; then
      local images_json
      images_json=$(echo "$reference" | tr ',' '\n' | jq -R . | jq -s .)
      body=$(echo "$body" | jq --argjson images "$images_json" '. + {image: $images}')
    else
      body=$(echo "$body" | jq --arg url "$reference" '. + {image: $url}')
    fi
  fi

  echo "$body"
}

poll_video() {
  local video_id="$1"
  local poll_interval="${2:-10}"
  local max_attempts="${3:-180}"  # 30 minutes at 10s
  local attempt=0

  while [ $attempt -lt $max_attempts ]; do
    attempt=$((attempt + 1))

    local response
    response=$(curl -s "https://apihub.agnes-ai.com/agnesapi?video_id=${video_id}" \
      -H "Authorization: Bearer ${AGNES_API_KEY}")

    local status
    status=$(echo "$response" | jq -r '.status // "unknown"')

    case "$status" in
      completed)
        local video_url
        video_url=$(echo "$response" | jq -r '.remixed_from_video_id')
        echo "$video_url"
        return 0
        ;;
      failed)
        local error_msg
        error_msg=$(echo "$response" | jq -r '.error // "Unknown error"')
        err "Video generation failed: $error_msg"
        return 1
        ;;
      in_progress)
        local progress
        progress=$(echo "$response" | jq -r '.progress // "?"')
        printf "\r  ⏳ [$attempt] In progress (%s%%) — waiting..." "$progress"
        ;;
      queued)
        printf "\r  🕐 [$attempt] Queued — waiting..."
        ;;
      *)
        printf "\r  [$attempt] Status: %s" "$status"
        ;;
    esac

    sleep "$poll_interval"
  done

  echo ""  # Newline after progress dots
  err "Timed out after $((max_attempts * poll_interval / 60)) minutes"
  return 1
}

# --- Text-to-Video ---
cmd_video() {
  local prompt="" output="output.mp4" num_frames=121 width=1152 height=768 fps=24
  local reference="" mode="ti2vid" negative="" seed=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--prompt) prompt="$2"; shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      -n|--frames) num_frames="$2"; shift 2 ;;
      -w|--width) width="$2"; shift 2 ;;
      -h|--height) height="$2"; shift 2 ;;
      -f|--fps) fps="$2"; shift 2 ;;
      -r|--reference) reference="$2"; shift 2 ;;
      --mode) mode="$2"; shift 2 ;;
      --negative) negative="$2"; shift 2 ;;
      --seed) seed="$2"; shift 2 ;;
      *) err "Unknown option: $1"; return 1 ;;
    esac
  done

  [ -z "$prompt" ] && { err "--prompt is required"; return 1; }

  # Validate num_frames
  local remainder=$(( (num_frames - 1) % 8 ))
  if [ "$remainder" -ne 0 ]; then
    err "num_frames ($num_frames) must satisfy 8n+1 rule (e.g., 81, 121, 161, 201, 241, 281, 321, 361, 401, 441)"
    return 1
  fi

  if [ "$num_frames" -gt 441 ]; then
    err "num_frames ($num_frames) exceeds maximum of 441"
    return 1
  fi

  local duration_sec
  duration_sec=$(echo "scale=1; $num_frames / $fps" | bc)
  info "Creating video: ${prompt:0:60}..."
  echo "   Duration: ~${duration_sec}s | Frames: $num_frames | FPS: $fps"
  echo "   Size: ${width}x${height} | Mode: $mode"

  local body
  body=$(create_video_task "$prompt" "$num_frames" "$width" "$height" "$fps" "$mode" "$reference" "$negative" "$seed")

  local response
  response=$(api_call "POST" "${AGNES_BASE}/videos" "$body") || return 1

  local video_id
  video_id=$(echo "$response" | jq -r '.video_id')

  if [ -z "$video_id" ] || [ "$video_id" = "null" ]; then
    err "Failed to create video task: $response"
    return 1
  fi

  ok "Task created: $video_id"
  info "Polling for completion (this may take a few minutes)..."

  local video_url
  video_url=$(poll_video "$video_id") || return 1

  echo ""  # Newline after progress
  info "Downloading video..."
  curl -s -o "$output" "$video_url"
  ok "Video saved to: $output"
  echo "   Video ID: $video_id"
  echo "   Duration: ~${duration_sec}s"
}

# --- Image-to-Video ---
cmd_i2v() {
  local prompt="" output="output.mp4" reference="" num_frames=121

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--prompt) prompt="$2"; shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      -r|--reference) reference="$2"; shift 2 ;;
      -n|--frames) num_frames="$2"; shift 2 ;;
      *) err "Unknown option: $1"; return 1 ;;
    esac
  done

  [ -z "$prompt" ] && { err "--prompt is required"; return 1; }
  [ -z "$reference" ] && { err "--reference <url> is required for i2v mode"; return 1; }

  cmd_video -p "$prompt" -o "$output" -n "$num_frames" -r "$reference"
}

# --- Keyframe Animation ---
cmd_keyframes() {
  local prompt="" output="output.mp4" reference="" num_frames=201

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--prompt) prompt="$2"; shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      -r|--reference) reference="$2"; shift 2 ;;
      -n|--frames) num_frames="$2"; shift 2 ;;
      *) err "Unknown option: $1"; return 1 ;;
    esac
  done

  [ -z "$prompt" ] && { err "--prompt is required"; return 1; }
  [ -z "$reference" ] && { err "--reference <url1,url2,...> is required for keyframes"; return 1; }

  # Verify we have at least 2 URLs
  local url_count
  url_count=$(echo "$reference" | tr ',' '\n' | grep -c .)
  if [ "$url_count" -lt 2 ]; then
    err "Keyframe mode requires at least 2 reference images (got $url_count)"
    return 1
  fi

  info "Creating keyframe animation with $url_count images..."
  cmd_video -p "$prompt" -o "$output" -n "$num_frames" -r "$reference" --mode keyframes
}

# --- Check Status ---
cmd_status() {
  local video_id="${1:-}"

  [ -z "$video_id" ] && { err "Usage: bash agnes-ai.sh status <video_id>"; return 1; }

  info "Checking status for: $video_id"

  local response
  response=$(curl -s "https://apihub.agnes-ai.com/agnesapi?video_id=${video_id}" \
    -H "Authorization: Bearer ${AGNES_API_KEY}")

  echo "$response" | jq .

  local status
  status=$(echo "$response" | jq -r '.status // "unknown"')

  case "$status" in
    completed)
      ok "Video is ready! Run: bash agnes-ai.sh download $video_id"
      ;;
    failed)
      err "Video generation failed"
      ;;
    *)
      info "Still waiting. Check again later."
      ;;
  esac
}

# --- Download Video ---
cmd_download() {
  local video_id="${1:-}" output="output.mp4"

  shift 2>/dev/null || true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -o|--output) output="$2"; shift 2 ;;
      *) shift ;;
    esac
  done

  [ -z "$video_id" ] && { err "Usage: bash agnes-ai.sh download <video_id> [-o output.mp4]"; return 1; }

  info "Fetching video: $video_id"

  local response
  response=$(curl -s "https://apihub.agnes-ai.com/agnesapi?video_id=${video_id}" \
    -H "Authorization: Bearer ${AGNES_API_KEY}")

  local status
  status=$(echo "$response" | jq -r '.status // "unknown"')

  if [ "$status" != "completed" ]; then
    err "Video is not ready (status: $status). Check with: bash agnes-ai.sh status $video_id"
    return 1
  fi

  local video_url
  video_url=$(echo "$response" | jq -r '.remixed_from_video_id')

  info "Downloading..."
  curl -s -o "$output" "$video_url"
  ok "Saved to: $output"
}

# --- Main ---
main() {
  check_api_key

  local command="${1:-}"

  case "$command" in
    image)      shift; cmd_image "$@" ;;
    i2i)        shift; cmd_i2i "$@" ;;
    video)      shift; cmd_video "$@" ;;
    i2v)        shift; cmd_i2v "$@" ;;
    keyframes)  shift; cmd_keyframes "$@" ;;
    status)     shift; cmd_status "$@" ;;
    download)   shift; cmd_download "$@" ;;
    help|--help|-h) show_help ;;
    "")
      show_help
      err "No command provided"
      exit 1
      ;;
    *)
      err "Unknown command: $command"
      echo "Run 'bash agnes-ai.sh help' for usage."
      exit 1
      ;;
  esac
}

main "$@"
