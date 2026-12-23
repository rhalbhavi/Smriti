# Future Feature: Automatic Relationship Identification

> **Status:** Future Feature (Out of scope for the current release)

## Current Behaviour
- Missed Call cards and Contact records display `Caller Name (Confirmed Relationship)` **only** when the contact record has an explicitly user-confirmed relationship (`ContactRecord.relationshipConfirmed == true` and non-empty `relationship`).
- If no explicitly confirmed relationship exists, only the caller's name is shown.
- The app never infers, guesses, or assigns relationships from names, photos, call logs, message content, or AI predictions.

## Planned Future Scope
1. **Explicit Consent & Verification Flow:**
   - Prompt the user to confirm or edit a suggested relationship before persisting it to `public.people.relationship`.
2. **Candidate Sources (Opt-in Only):**
   - Family tree / caregiver setup entries.
   - User-confirmed contact annotations during onboarding or contact editing.
3. **Platform & Privacy Safeguards:**
   - On Android, any call-log integration must use runtime `READ_CALL_LOG` permission strictly within Google Play policy guidelines.
   - On iOS and Web, where call logs are restricted/unavailable, display an explicit unavailable state without scraping or workarounds.
