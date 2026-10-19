# Bulk grant-links

Curatr does not generate several grant-links in one go. An owner inviting a group invites them one at a time from the Share List sheet.

## Why this is out of scope

A grant-link is single-use and for one invitee (CONTEXT.md, Permission; ADR-0004), so every link still has to go to a different person through its own trip through the share sheet. Batching them up front only saves the "New Invite" tap and the permission choice per person. That saving is too small to pay for what a batch brings with it:

- A UI for choosing how many links, and a permission for each or for the whole batch.
- An upper bound on the batch size.
- Links generated but never sent. A grant-link is a bearer link that stays live for `app_config.grant_link_lifetime` (7 days), and an unclaimed one can't be listed or withdrawn today. A batch makes it easy to leave several working invites lying around that the owner can't see or cancel.

If inviting a group ever does become painful, the cheaper fix is in the existing flow: offer "Invite Another" after a link is sent, which makes and shares the next link of the same Permission in one tap. Only links that are actually shared exist, so nothing is left unsent and unseen.

A multi-use group link (one link many people can claim) is a separate idea. It would change what a grant-link is and needs its own decision and ADR.

## Prior requests

- #106 — "Sharing: invite several people at once (bulk grant-links)"
