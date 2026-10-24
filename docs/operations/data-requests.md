# Data requests and complaints

The Account's own Profile has a "Your Data" section (#194). Its two request rows open an email to
support@getcuratr.app with the subject filled in and the Account's Handle in the body. Find the
Account by its Handle:

```sql
select account_id from profile where handle = '<handle>';
```

## "Request a copy of my data"

A subject access request (GDPR / UK GDPR Art. 15). Reply within **one month** of receiving it. Send
what Curatr holds for the Account: its Profile, its Lists with their Entries and Photos, the grants
it holds and has given, its Watches, its Voice Entry consent and transcripts, its Reports sent, and
its subscription record. Check the sender is the Account's owner first. If the email address isn't
one the Account signed in with, ask them to send the request from the app, so the Handle comes from
the signed-in Account.

## "Complaint about how Curatr uses my data"

A complaint to the controller (DPA 2018 s.164A, in force since 19 Jun 2026). **Acknowledge it within
30 days.** Then look into it, keep the person told how it's going, and tell them the outcome. Say
that they can also complain to the Information Commission (UK) or their own data protection
authority (EU).

## Voice Entry consent

An Account turns Voice Entry off itself from "Your Data", so there's nothing to do. Turning it off
stops new recordings being sent. Its transcripts stay until Account Deletion, as the privacy policy
says.
