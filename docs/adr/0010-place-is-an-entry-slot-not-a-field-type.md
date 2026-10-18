# A Place belongs to the Entry, not to a Field

#132 asked for "where an Entry happened" as a new **Field Type**, Location, limited to one per
Schema. We decided instead that a **Place** belongs to the Entry, in the same way as **Rating**: the
Entry holds the value, and the Schema has only two switches, whether the List uses Places and
whether it requires one. One Place per Entry then holds because of how it is modelled, and later
features such as a map of a List, a map across Lists, or filtering by area read from one fixed
slot rather than from "whichever Field is the Location one".

## Considered options

- **A Location Field Type, at most one per Schema.** Rejected: it would be the only Field Type with
  a count limit, which needs a rule in both the builder and the database. It would also leave every
  map-shaped feature looking up which Field holds the place. The one advantage, that the owner can
  name it ("Restaurant", "Viewpoint"), is small.
- **A slot on the Entry, switched per List (chosen).** Rating already shows that an Entry-owned
  value can be optional per List, which was the main argument for a Field.

## Consequences

- A Place is not a Field. It doesn't appear among the Schema's Fields, can't be renamed or
  reordered, and doesn't follow ADR-0001's value-table layout. Its values live with the Entry.
- Switching Places off or on follows the Schema's non-destructive rule (ADR-0002), like Ratings:
  turning it off hides values without discarding them.
