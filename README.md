<div align="center">

  <img width="1920" height="451" alt="image" src="https://github.com/user-attachments/assets/f82ac0ec-eb82-4467-a9d0-abf99dc96c7d" />

  ## Multilingual AI companion helping seniors & people living with memory difficulties/dementia through voice interactions, personalized experiences, contact and photo recognition, and activities.

</div>

## Workspace

The Flutter client is in [`mobile/`](mobile/), the FastAPI foundation is in [`backend/`](backend/), and the private data schemas are in [`supabase/migrations/`](supabase/migrations/). Smriti requires authentication and verified phone numbers; no credentials are checked in. Apply the migrations, including the verified-phone access gate, to the Supabase project before enabling cloud records.

See [mobile/README.md](mobile/README.md) and [backend/README.md](backend/README.md) for local setup and current limitations.
  
