// What `open_share_link` answers: `shared_list_preview`'s shape (20261008120000_sharing_grants_and_watch.sql),
// with `schema` as `load_schema` builds it and each Entry as `entry_json` does. Typed as far as it's
// a description of that answer, Photos included; the Schema builder's bookkeeping
// (`has_values`, `missing_count`, `in_use`, ...) is left out.

export type FieldType =
  | "text"
  | "number"
  | "date"
  | "boolean"
  | "single_select"
  | "multi_select"
  | "photo";

export interface SharedListOption {
  id: string;
  name: string;
  retired: boolean;
}

export interface SharedListField {
  id: string;
  name: string;
  type: FieldType;
  position: number;
  options: SharedListOption[];
}

export interface SharedListValue {
  field_id: string;
  type: FieldType;
  field_option_id: string | null;
  text_value: string | null;
  number_value: number | null;
  /** A calendar day, `YYYY-MM-DD`, with no time zone. */
  date_value: string | null;
  boolean_value: boolean | null;
}

export interface SharedListPhoto {
  id: string;
  /** Null for the Entry's Main Photo. */
  field_id: string | null;
  position: number;
}

/** Where an Entry happened (CONTEXT.md, Place), as `entry_json` gives it: a snapshot taken when it
 * was picked -- always a point, a name and an address only where known. */
export interface SharedListPlace {
  latitude: number;
  longitude: number;
  name: string | null;
  address: string | null;
}

export interface SharedListEntry {
  id: string;
  name: string;
  /** 0.0 to 10.0, one decimal place; null is unrated, which zero is not. */
  rating: number | null;
  values: SharedListValue[];
  photos: SharedListPhoto[];
  /** Null for none, and always null while the List has Places off. */
  place: SharedListPlace | null;
  /** Whether the List marks this Entry as a Favorite (#192). Every List has them; never hidden. */
  favorite: boolean;
}

/** How `profile_summary` names an Account: its Handle, and its display name if it has one. */
export interface ProfileSummary {
  handle: string;
  display_name: string | null;
}

export interface SharedList {
  list_id: string;
  permission: "view" | "edit";
  /** Null only for an Account that predates Profiles and hasn't signed in since. */
  owner: ProfileSummary | null;
  details: {
    name: string;
    description: string | null;
    icon: unknown;
    visibility: "private" | "public";
  };
  schema: {
    rating_enabled: boolean;
    rating_required: boolean;
    places_enabled: boolean;
    places_required: boolean;
    fields: SharedListField[];
  };
  /** Newest first, as `load_entries` orders them -- the one fixed order the List page shows (#22). */
  entries: SharedListEntry[];
}

/** One List on a Profile, as `load_profile` gives it: what its card shows, and the Share Link it
 * opens. */
export interface ProfileList {
  list_id: string;
  share_token: string;
  details: {
    name: string;
    description: string | null;
    /** As `list.icon` holds it: `{kind: "symbol", name, icon_color, background_color}`,
     * `{kind: "photo", photo_id}`, or null. `icon_color` is a font colour, kept but not drawn
     * (ADR-0018). */
    icon: unknown;
  };
  /** Who owns it, when it's a List the Account holds an edit grant on; null for its own. */
  owner: ProfileSummary | null;
}

/** What `load_profile` answers: what `/@handle` shows. */
export interface Profile {
  handle: string;
  display_name: string | null;
  /** At most 160 characters; null when the Account hasn't written one. */
  bio: string | null;
  /** The profile picture's object in the `photo` bucket; null shows the default icon. */
  picture_photo_id: string | null;
  /** Newest first. */
  lists: ProfileList[];
}

/** `report_category`: what a Report may be about. Copyright isn't one -- a claim goes to the
 * designated agent instead (CONTEXT.md, Report). */
export const REPORT_CATEGORIES = [
  "sexual_content",
  "violence_or_hate",
  "harassment",
  "illegal",
  "other",
] as const;

export type ReportCategory = typeof REPORT_CATEGORIES[number];
