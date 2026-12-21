# llama.cpp

The SOV-Omni-1-Mini runner enables the audio patch from
[lavendercomputing/SOV-Omni-1-Mini-GGUF](https://huggingface.co/lavendercomputing/SOV-Omni-1-Mini-GGUF/blob/06cc9f53125ca98f21c28a899680888a2ce0044b/llama.cpp-sov-omni-audio.patch)
against the exact llama.cpp commit specified by the quant publisher. It corrects
Whisper padding, frame stacking, and audio embedding counts for the supplied
Ultravox projector. Retain the patch and test until upstream implements the
same preprocessing and metadata semantics.

The recipe builds only the server and synthetic multimodal test. It disables
UI downloads/builds, the connect tool, subprocess support, and HTTPS. The
synthetic test checks embedding counts at both stack and 30-second chunk
boundaries without real model weights. It does not establish audio quality
or GPU performance. The server's offline flag is not a runtime sandbox.
