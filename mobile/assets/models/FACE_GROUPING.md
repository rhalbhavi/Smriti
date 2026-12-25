# On-device face grouping model

Smriti uses `face_detection_tflite` 7.0.3 and its LiteRT runtime for local face
detection, landmark alignment, and face embeddings. The runtime is opt-in in
Gallery. It can fetch the required model files once if they are not bundled;
photo bytes and face embeddings are never sent to that model host.

Model files used:

- `face_detection_back.tflite` — Google MediaPipe BlazeFace detector, Apache-2.0.
- `face_landmark.tflite` — Google MediaPipe face landmarks, Apache-2.0.
- `intel0095_float32.tflite` — Intel Open Model Zoo face re-identification
  embedding model, Apache-2.0 weights.

Intel does not identify the embedding model's training set. The package
maintainer believes it may be VGGFace2 based on the published classifier shape
and training toolbox. VGGFace2's former terms and the training images' original
copyrights may still apply to model use. The package provides its model
attribution and notices through Flutter's license registry when the model
loads. Review those notices before distributing the app.

The model produces biometric face vectors. Smriti runs it only after the user
turns on face grouping. Embeddings, names, and relationships remain in
account-scoped encrypted local storage. Turning grouping off clears that data.
The current grouping threshold is conservative but has not been validated on
Smriti's target population or family photo collections; users can correct
labels, and the app does not claim identity accuracy.
