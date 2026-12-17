#!/usr/bin/env python3
"""Offline test for the converted two-output graph. Independent Python
processes keep incompatible TensorFlow/ORT protobuf packages separate.

Use two runs in order. Both use numpy 1.26.4:
  python tool/verify_face_landmarks.py reference --task assets/models/face_landmarker.task
  python tool/verify_face_landmarks.py verify --model assets/models/face_landmarks.onnx
Optionally pass --input /path/to/input.npy to reference for a local photo
crop in RGB NCHW float32 [0,1]. Keep the output fixture out of source control.
"""
import argparse
import json
import hashlib
from pathlib import Path
from zipfile import ZipFile

import numpy as np


def reference(args):
    import tensorflow as tf

    with ZipFile(args.task) as archive:
        source = archive.read("face_landmarks_detector.tflite")
    interpreter = tf.lite.Interpreter(model_content=source, num_threads=2)
    interpreter.allocate_tensors()
    input_id = interpreter.get_input_details()[0]["index"]
    outputs = {d["name"]: d["index"] for d in interpreter.get_output_details()}
    shape = (1, 3, 256, 256)
    tensors = [np.full(shape, fill, dtype=np.float32) for fill in [0, .5, 1]]
    tensors.append(np.random.default_rng(17).random(shape, dtype=np.float32))
    if args.input:
        tensors.append(np.load(args.input, allow_pickle=False))

    results = []
    for data in tensors:
        interpreter.set_tensor(input_id, data.transpose(0, 2, 3, 1))
        interpreter.invoke()
        xyz = interpreter.get_tensor(outputs["Identity"]).reshape((1, 478, 3))
        logit = interpreter.get_tensor(outputs["Identity_1"]).item()
        results.append((xyz, 1.0 / (1.0 + np.exp(-logit))))
    args.fixture.parent.mkdir(parents=True, exist_ok=True)
    np.savez(args.fixture, crops=tensors, xyz=[r[0] for r in results],
             presence=[r[1] for r in results])


def verify(args):
    import onnxruntime as ort

    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(str(args.model), sess_options=options,
                                   providers=['CPUExecutionProvider'])
    data = np.load(args.fixture, allow_pickle=False)
    results = []
    for crop, xyz, presence in zip(data['crops'], data['xyz'], data['presence']):
        points, prob = session.run(['landmarks', 'presence'], {'image': crop})
        error = np.abs(points - xyz)
        results.append(dict(presence=prob.item(), presenceError=abs(prob.item()-presence),
                            maxXYZ=float(error.max()), meanXYZ=float(error.mean())))
        assert points.shape == (1, 478, 3) and prob.shape == (1, 1)
        np.testing.assert_allclose(points, xyz, rtol=0, atol=.01)
        np.testing.assert_allclose(prob.item(), presence, rtol=0, atol=1e-5)
    assert max(item['presence'] for item in results[:3]) < .05
    print(json.dumps(dict(model=hashlib.sha256(args.model.read_bytes()).hexdigest(),
                          results=results), indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['reference', 'verify'])
    parser.add_argument('--task', type=Path, default=Path('assets/models/face_landmarker.task'))
    parser.add_argument('--model', type=Path, default=Path('assets/models/face_landmarks.onnx'))
    parser.add_argument('--input', type=Path)
    parser.add_argument('--fixture', type=Path, default=Path('build/mesh_reference.npz'))
    args = parser.parse_args()
    (reference if args.mode == 'reference' else verify)(args)
