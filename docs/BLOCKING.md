# Blocking

How staff keep someone out of an event, and let them back in. Agreed with
Jose on 2026-11-22, from the review against Apple's design principles
("let people recover from mistakes").

## What a block does

From a message on the manage screen, **Block** (the circle-with-a-line
icon; on touch screens, in the long-press menu) asks first:

> Block this person? All their messages are deleted and they cannot join again.

When confirmed:

1. Everything the person wrote in the event is deleted, and so are the
   replies under it. **This part can't be undone.**
2. Their phone leaves the room at once, with "You can no longer take part
   in this event."
3. They can't join again: opening the event sends them to the home page
   with the same message.
4. The manage screen says "Blocked. Their messages were deleted."
5. The Audit Log records `event.attendee_blocked`.

A person is known by what the room knows them by: an attendee by the random
code in their browser's cookie, someone signed in by their account. A block
is for this event only.

## Undoing it

**Message settings** on the manage screen lists the people blocked from the
event, newest first: the name from their latest message ("No name given"
when they never typed one), when they were blocked, and **Unblock**.

Unblocking lets them join again straight away. Their deleted messages don't
come back. It asks nothing first, since it's the safe direction, and says
"Unblocked. They can join again." The Audit Log records
`event.attendee_unblocked`. Everyone with the manage screen open sees the
list change.

Blocks made before 2026-11-22 were kept as codes only. They were copied
into the new list without a name, so they show as "No name given".

## How it is built

- `Claper.Blocks`: `block/3`, `unblock/2`, `blocked?/2`, `list_blocks/1`,
  and `subscribe/1` for the manage screens.
- `Claper.Blocks.Block`, table `event_blocks`: the event, the
  `identifier` (the attendee's code, or the user id as text), the `name`,
  who blocked them (`blocked_by_id`) and when. One row per person per event.
- `ClaperWeb.EventLive.Show` checks `blocked?/2` when a phone opens the
  event, and leaves on the `{:banned, identifier}` broadcast a block sends.
- The list is part of `ClaperWeb.EventLive.ManageMessagesOptionsComponent`.
- Migration `20261122100000_create_event_blocks`: creates the table,
  copies the old `presentation_states.banned` codes into it, and removes
  that column. Rolling back puts them back.

## Other deletes on the manage screen

On a computer, a reply's delete button appears on hover. On a phone or
tablet, a long press on the reply shows it (only the reply's own delete,
never the message's actions, so a press on a reply can't delete the message
above it). Deleting a message, a reply or a form response asks first ("This cannot be
undone."), says so afterwards ("Message deleted", "Reply deleted",
"Response deleted"), and is written to the Audit Log
(`event.message_deleted`, `event.reply_deleted`,
`event.form_response_deleted`) with the author's name, never what they
wrote.
