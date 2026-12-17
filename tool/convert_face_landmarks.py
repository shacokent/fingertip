#!/usr/bin/env python3
"""Offline conversion of the existing MediaPipe .task landmark subgraph.

From the Flutter project directory (cached tool packages, Python 3.12):
uv run --offline --with numpy==1.26.4 --with onnx==1.17.0 --with tflite==2.18.0 python tool/convert_face_landmarks.py
No model download, training, new app dependency or sample-specific data.
"""
import argparse
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper
import tflite as tf

MEMBER = "face_landmarks_detector.tflite"
SOURCE_SHA = "c7d54204ce0448474c7f3fa9af494787c0965cbdd6f20fc72867e43046bd43d5"


def convert(task):
    with ZipFile(task) as archive:
        payload = archive.read(MEMBER)
    if sha256(payload).hexdigest() != SOURCE_SHA:
        raise ValueError(f"Unexpected {MEMBER}; revalidate graph and output semantics first.")
    model = tf.Model.GetRootAsModel(payload, 0)
    graph = model.Subgraphs(0)
    names = {i: k for k, i in vars(tf.BuiltinOperator).items() if isinstance(i, int)}
    points, logit, _ = map(int, graph.OutputsAsNumpy())
    nodes, constants, params = [], {}, {}

    def name(i):
        return 'image' if i == graph.Inputs(0) else f't{i}'

    def constant(key, array):
        if key not in constants:
            constants[key] = numpy_helper.from_array(np.ascontiguousarray(array), key)
        return key

    def read(index, dtype):
        tensor = graph.Tensors(index)
        raw = model.Buffers(tensor.Buffer()).DataAsNumpy()
        return np.frombuffer(raw, dtype=dtype).reshape(tensor.ShapeAsNumpy())

    def options(cls):
        opt = cls()
        table = op.BuiltinOptions()
        opt.Init(table.Bytes, table.Pos)
        return opt

    for i in range(graph.OperatorsLength()):
        op = graph.Operators(i)
        kind = names[model.OperatorCodes(op.OpcodeIndex()).BuiltinCode()]
        ins = list(map(int, op.InputsAsNumpy()))
        out = op.Outputs(0)
        x = name(ins[0])
        target = [name(out)]
        if kind == 'DEQUANTIZE':
            # Constants are fp16, not integer-quantized. Preserve every
            # source value and promote once instead of casting at runtime.
            if graph.Tensors(ins[0]).Type() != tf.TensorType.FLOAT16:
                raise ValueError("Expected half-precision source tensor")
            params[out] = read(ins[0], '<f2').astype('<f4')
        elif kind in ('CONV_2D', 'DEPTHWISE_CONV_2D', 'MAX_POOL_2D'):
            pool = kind == 'MAX_POOL_2D'
            depthwise = kind == 'DEPTHWISE_CONV_2D'
            opt = options(tf.Pool2DOptions if pool else
                          tf.DepthwiseConv2DOptions if depthwise else tf.Conv2DOptions)
            if opt.FusedActivationFunction() != tf.ActivationFunctionType.NONE:
                raise ValueError("Unsupported fused activation")
            attrs = dict(strides=[opt.StrideH(), opt.StrideW()],
                         auto_pad='SAME_UPPER' if opt.Padding() == tf.Padding.SAME else 'VALID')
            if pool:
                nodes.append(helper.make_node('MaxPool', [x], target, **attrs,
                                              kernel_shape=[opt.FilterHeight(), opt.FilterWidth()]))
            else:
                w, b = ins[1:]
                # OHWI => OIHW, depthwise 1HWO => O1HW.
                kernel = params[w].transpose((3, 0, 1, 2) if depthwise else (0, 3, 1, 2))
                group = int(graph.Tensors(ins[0]).Shape(3)) if depthwise else 1
                args = [x, constant(name(w), kernel), constant(name(b), params[b])]
                nodes.append(helper.make_node('Conv', args, target, **attrs, group=group,
                                              dilations=[opt.DilationHFactor(), opt.DilationWFactor()]))
        elif kind == 'PRELU':
            alpha = ins[1]
            slope = constant(name(alpha), params[alpha].transpose(2, 0, 1))
            nodes.append(helper.make_node('PRelu', [x, slope], target))
        elif kind == 'ADD':
            if options(tf.AddOptions).FusedActivationFunction() != tf.ActivationFunctionType.NONE:
                raise ValueError("Unsupported fused activation")
            nodes.append(helper.make_node('Add', [x, name(ins[1])], target))
        elif kind == 'PAD':
            pads = read(ins[1], '<i4')[[0, 3, 1, 2]].T.flatten().astype('<i8')
            nodes.append(helper.make_node('Pad', [x, constant(name(ins[1]), pads)], target))
        elif kind in ('LOGISTIC', 'RESHAPE'):
            # The third output belongs to a separate expression classifier.
            continue
        else:
            raise ValueError(f"Unsupported source operation: {kind}")

    nodes.append(helper.make_node('Sigmoid', [name(logit)], ['confidence']))
    for x, label, dims in [(name(points), 'landmarks', [1, 478, 3]),
                           ('confidence', 'presence', [1, 1])]:
        shape = constant(label + '_shape', np.array(dims, dtype='<i8'))
        nodes.append(helper.make_node('Reshape', [x, shape], [label]))

    # Retain only nodes reachable from the two requested outputs.
    used = {'landmarks', 'presence'}
    reachable = []
    for node in reversed(nodes):
        if used.intersection(node.output):
            reachable.append(node)
            used.update(node.input)

    def info(label, shape):
        return helper.make_tensor_value_info(label, TensorProto.FLOAT, shape)

    network = helper.make_graph(
        list(reversed(reachable)), 'face_landmarks',
        [info('image', [1, 3, 256, 256])],
        [info('landmarks', [1, 478, 3]), info('presence', [1, 1])],
        [value for key, value in constants.items() if key in used])
    result = helper.make_model(network, producer_name='fingertip',
                               opset_imports=[helper.make_opsetid('', 13)], ir_version=8)
    result.doc_string = ('Derived from face_landmarker.task/' + MEMBER + ' SHA256 ' + SOURCE_SHA
                         + '. RGB float32 [0,1], XYZ in 256px crop coordinates, sigmoid presence.')
    onnx.checker.check_model(result, full_check=True)
    return result.SerializeToString(deterministic=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--task', type=Path, default=Path('assets/models/face_landmarker.task'))
    parser.add_argument('--out', type=Path, default=Path('assets/models/face_landmarks.onnx'))
    args = parser.parse_args()
    data = convert(args.task)
    args.out.write_bytes(data)
    print(sha256(data).hexdigest(), args.out)
