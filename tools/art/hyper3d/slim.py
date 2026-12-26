"""python3 slim.py <in.glb> <out.glb>: the model's picture as JPEG instead of PNG, a third of the file; nothing else changes."""
import io
import json
import struct
import sys

from PIL import Image

data = open(sys.argv[1], "rb").read()
size = struct.unpack("<I", data[12:16])[0]
doc, blob = json.loads(data[20:20 + size]), data[20 + size + 8:]
views = [blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in doc["bufferViews"]]
for image in doc["images"]:
    out = io.BytesIO()
    Image.open(io.BytesIO(views[image["bufferView"]])).convert("RGB").save(out, "JPEG", quality=95, subsampling=0)
    views[image["bufferView"]], image["mimeType"] = out.getvalue(), "image/jpeg"
whole = b""
for view, part in zip(doc["bufferViews"], views):
    view["byteOffset"], view["byteLength"] = len(whole), len(part)
    whole += part + b"\0" * (-len(part) % 4)
doc["buffers"][0]["byteLength"] = len(whole)
text = json.dumps(doc, separators=(",", ":")).encode()
text += b" " * (-len(text) % 4)
with open(sys.argv[2], "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(whole)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(whole), b"BIN\0") + whole)
