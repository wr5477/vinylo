"""Stores the large weights of Supertonic 3 in 8 bits, from the 32-bit original. See README.md."""
import os
import shutil
import sys

import numpy as np
import onnx
from onnx import helper, numpy_helper


def quantize(w, axis):
    x = np.moveaxis(w, axis, 0)
    flat = x.reshape(x.shape[0], -1)
    top = np.abs(flat).max(1, keepdims=True)
    top[top == 0] = 1
    scale = (top / 127).astype(np.float32)
    q = np.clip(np.rint(flat / scale), -127, 127).astype(np.int8).reshape(x.shape)
    return np.ascontiguousarray(np.moveaxis(q, 0, axis)), scale.ravel()


def shrink(src, dst):
    model = onnx.load(src)
    graph = model.graph
    uses = {}
    for node in graph.node:
        for i, name in enumerate(node.input):
            uses.setdefault(name, set()).add((node.op_type, i))
    kept, nodes = [], []
    for t in graph.initializer:
        w = numpy_helper.to_array(t)
        # The channels: rows of an embedding, outputs of a convolution, columns of a matrix.
        axis = {"Conv1": 0, "Gather0": 0, "MatMul1": w.ndim - 1}.get("".join(f"{o}{i}" for o, i in uses.get(t.name, ())))
        if axis is None or w.dtype != np.float32 or w.size <= 4096 or w.ndim < 2:
            kept.append(t)
            continue
        q, scale = quantize(w, axis)
        parts = [t.name + s for s in ("_q", "_s", "_z")]
        kept += [numpy_helper.from_array(a, n) for a, n in zip((q, scale, np.zeros(len(scale), np.int8)), parts)]
        nodes.append(helper.make_node("DequantizeLinear", parts, [t.name], axis=axis))
    nodes += graph.node
    del graph.initializer[:], graph.node[:]
    graph.initializer.extend(kept)
    graph.node.extend(nodes)
    note = model.metadata_props.add()
    note.key, note.value = "changed", "Weights quantized by Vinylo from Supertone/supertonic-3"
    onnx.save(model, dst)


if __name__ == "__main__":
    src, dst = sys.argv[1:3]
    for name in ("vector_estimator", "vocoder", "text_encoder"):
        shrink(os.path.join(src, name + ".onnx"), os.path.join(dst, name + ".onnx"))
    for name in ("duration_predictor.onnx", "tts.json"):
        shutil.copy(os.path.join(src, name), dst)
