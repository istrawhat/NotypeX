# Third-party notices

NotypeX includes or downloads the following. Each keeps its own license.

## Libraries built into NotypeX

- **FluidAudio** (FluidInference), Apache License 2.0. https://github.com/FluidInference/FluidAudio
- **NemoTextProcessing** (FluidInference text-processing-rs), Apache License 2.0. https://github.com/FluidInference/text-processing-rs

## Models NotypeX downloads on request

NotypeX doesn't ship these models; it downloads them only when you choose them in Models.

- **Parakeet Unified English 0.6B** (NVIDIA), CoreML conversion by FluidInference.
  Licensed by NVIDIA Corporation under the NVIDIA Open Model License.
  https://huggingface.co/nvidia/parakeet-unified-en-0.6b
  License: https://www.nvidia.com/en-us/agreements/enterprise-software/nvidia-open-model-license
- **Qwen3.5** 0.8B / 2B / 4B (Alibaba Qwen team), GGUF builds by Unsloth, for cleanup on this Mac.
  Licence on each model page: https://huggingface.co/Qwen/Qwen3.5-2B (and -0.8B, -4B)

## Programs NotypeX uses if installed

- **llama.cpp** (`llama-server`, ggml-org), MIT License. Not bundled: NotypeX runs the copy from
  Homebrew (`brew install llama.cpp`). https://github.com/ggml-org/llama.cpp
