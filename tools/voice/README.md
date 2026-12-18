# Natural voice model

`app/assets/voice` is [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) (Supertone Inc.,
OpenRAIL-M) with its weights stored in 8 bits, one scale per channel: 399 MB becomes 105 MB, and it
stays closer to the original than the int8 build of sherpa-onnx. The app runs it with `sherpa_onnx`.

    pip install onnx numpy
    python shrink.py <folder with the original onnx files> ../../app/assets/voice

`duration_predictor.onnx` and `tts.json` are the originals; `unicode_indexer.bin` and `voice.bin` come
from sherpa-onnx's `sherpa-onnx-supertonic-3-tts-int8-2026-05-11`. After a change, raise `_version`
and the sizes in `app/lib/app/natural_voice.dart`.
