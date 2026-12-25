# Bundled local language model

Smriti bundles `Qwen3-0.6B-IQ3_M.gguf`, an IQ3_M quantization of Qwen3 0.6B.
The exact artifact is pinned to revision `b3d33231297d7b999d94fb262c223b7562675b1c`
of [`NANI-Nithin/Qwen3-0.6B-GGUF`](https://huggingface.co/NANI-Nithin/Qwen3-0.6B-GGUF/tree/b3d33231297d7b999d94fb262c223b7562675b1c).
Its expected SHA-256 is `06fc6ff36bc17889b5f04a3f624aeb79b2e1cc3cb6f1180a9b8cea61893af42f`.

The model follows the Qwen3 base-model license, Apache-2.0. See the
[Qwen3 model card](https://huggingface.co/Qwen/Qwen3-0.6B) and the bundled
`LICENSE` file. Quantized weights are about 403 MB. Native builds include the
weights in the app package and copy them once into app-private support storage
for llama.cpp to memory-map. Web builds include the same asset and load it from
the app origin on first Chat use.
