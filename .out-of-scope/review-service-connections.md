# Connections to review services

Curatr does not connect a List to an outside review service, such as Letterboxd, Google Maps reviews, Goodreads, Trakt or MyAnimeList. It doesn't bring a service's reviews in by recognising its export file, keep a List in step with a service, or send Curatr's Entries out to one as a mirror. Curatr is where the user keeps their Lists; it doesn't try to be the hub that feeds other review apps.

## Why this is out of scope

Whatever form a connection takes, only some services would ever support it. That leaves the feature inconsistent: it works for one kind of List and not the next, for reasons the user can't see and Curatr can't fix.

- **Sending out, with Curatr as the source of truth** (an Entry saved in Curatr is posted to the service), needs each service to let an app write reviews on the user's behalf. As checked in November 2026, only a few do (MyAnimeList, AniList, Trakt with commercial approval, TMDB ratings, Discogs). Letterboxd's API is by request only, with no published criteria. Google Maps offers no way for an app to post a consumer's review at all, and nor do Goodreads, IMDb, StoryGraph, Beli, Vivino or Rate Your Music. Anything beyond the official routes (the user's password, imitating the app, scraping) breaks those services' terms and breaks often.
- **A live connected List** adds two-way conflicts on top, and Google can't take part in either direction.
- **Bringing a service's file in** is possible for more services, but on its own it doesn't deliver what was wanted: Curatr staying the one place, with the services following it.

Each connection would also need its own pieces: a List made for that service's fields, picking each Entry's item from a catalogue (a film by TMDB ID, a book by ISBN), signing in to the service, a backend that retries, and a lossy conversion of Curatr's 0.0 to 10.0 Rating onto the service's scale. That's a lot of per-service work for a result that only covers part of the services people use.

What remains possible without this: **Spreadsheet Import** reads a CSV a service exports, with the columns matched by hand, and **Spreadsheet Export** writes a file the user can adapt for another app. Neither is service-specific.

If one service ever becomes the one most people want, and it offers an official write route, a single connection to it could be reconsidered on its own. That needs its own decision, not a reopening of this one.

## Prior requests

- #241: "Connect a List to Google Maps reviews, Letterboxd and similar services"
