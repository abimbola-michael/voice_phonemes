"""Export the multilingual phoneme recognizer to ONNX (int8).
pip install torch transformers onnx onnxruntime huggingface_hub
Output: assets/model/model.int8.onnx + vocab.json"""
import json, torch
from huggingface_hub import hf_hub_download
from transformers import Wav2Vec2ForCTC
from onnxruntime.quantization import quantize_dynamic, QuantType

MODEL = "facebook/wav2vec2-xlsr-53-espeak-cv-ft"
v = json.load(open(hf_hub_download(MODEL, "vocab.json"), encoding="utf8"))
tokens = [None] * (max(v.values()) + 1)
for t, i in v.items(): tokens[i] = t
json.dump({"tokens": tokens, "blank": v["<pad>"]}, open("assets/model/vocab.json", "w", encoding="utf8"), ensure_ascii=False)

class W(torch.nn.Module):
    def __init__(s, m): super().__init__(); s.m = m
    def forward(s, x): return s.m(x).logits

m = Wav2Vec2ForCTC.from_pretrained(MODEL).eval()
torch.onnx.export(W(m), torch.randn(1, 48000), "model.onnx", opset_version=17,
    dynamo=False,
    input_names=["input_values"], output_names=["logits"],
    dynamic_axes={"input_values": {1: "n"}, "logits": {1: "t"}})
quantize_dynamic("model.onnx", "assets/model/model.int8.onnx", weight_type=QuantType.QInt8)
print("done")
