# Gentle Recall implementation

Gentle Recall is an optional way to revisit details the user or family has
actually saved. It is not a memory test or a medical feature. Every prompt can
be skipped, and saved stories can be edited or deleted.

## Current coverage

- `GentleRecallService` builds recognition, supported-recall, and open-question
  prompts for photo, video, music, contact, story, place, calendar, and chat
  contexts.
- Hints and detail views use only the context's confirmed details and saved
  stories. The current chat fallback quotes matching saved story text or
  confirmed context fields and otherwise says that no matching story is saved.
- The AI-response validator rejects context mismatches, empty/oversized prompts,
  and discouraging or test-like language. It filters actions and always adds
  Skip. Any model-provided hint is ignored and replaced with a locally derived
  hint.
- The reusable card supports Tell a story, Give me a hint, Show saved details,
  Talk about this, Just enjoy, and Skip. Users can switch among three prompt
  styles. Home can show a dismissible Little Moment when a story exists; the
  setting can disable suggestions.
- Chat messages can be saved as stories. Saved story CRUD, search and favourites
  are available in Memories. Contact profiles and the photo viewer accept saved
  stories and explicitly confirmed details as recall context.

## Data and feature limits

- Story and context data currently lives in app memory for the current session.
  It is lost when the app process restarts. No durable repository or migration
  is connected to Gentle Recall.
- No AI provider is connected. Only the local prompt catalog, local validation,
  and saved-data chat fallback run today. General questions still receive the
  existing AI-phase placeholder.
- Family contributions have a source/contributor field in the model, but there
  is no family account, consent, permission, or sharing workflow.
- The Home Small Moments card opens the system/browser picker after the user
  taps Choose photos, then keeps only those selected images in session memory
  for its swipeable slideshow. This does not import images into the Photos
  gallery. No photo, video, face, or object recognition is implemented. Music
  playback/history and Familiar Worlds are also not present; these contexts are
  ready for integration but have no connected content source.
- Story entry is text based. A user may use keyboard dictation provided by their
  device, but the app does not record or upload audio.
- Prompts and story editor copy are currently English. The context model carries
  a language code, but recall prompt localization has not yet been implemented.

## Safety constraints for future AI integration

1. Keep `confirmedDetails` and saved story text as the only facts available for
   memory responses. Do not infer people, relationships, places, dates, or
   events.
2. Validate every generated response with `validateResponse` before rendering.
   Never accept model-supplied hints as verified facts.
3. Keep skip, dismissal, just-enjoy, editing, and deletion available without
   pressure. Do not add scores, correction, failure states, or diagnostic claims.
4. Add durable, permission-checked family sharing only after authenticated
   ownership and contribution consent are designed and covered by backend RLS.
5. Add media recall only when the app has an authorized source for that media
   and verified metadata. Do not claim face recognition or device-library access
   before those integrations exist.

Unit coverage is in `test/gentle_recall_service_test.dart`.
