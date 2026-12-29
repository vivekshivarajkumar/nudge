# Nudge PQ Ratchet

> Historical notes for the previous protocol. For this branch see [Turning Keys 1.5](turning-keys-1.5.md). The older group rules and test counts below do not apply.

One post-quantum double ratchet for every pair of phones, and a separate ID and mailbox for every friend and group.

- [What is done and what is missing](#what-is-done-and-what-is-missing)
- [How it works](#how-the-ratchet-works)
- [Known limits](#known-limits)
- [Compared with the others](#ten-scenarios)

## What is done and what is missing

As of 29 December 2026: version 3.0.0. In it **every ID stands for quantum-safe keys**, every start of a conversation is checked, and "Hide my IP address" is on from the start.

Every ID is a new one, so older versions cannot write to 3.0.0 and it cannot read their chats. It asks once, and then begins with empty chats. Name, picture, theme and sticker packs stay.

**Built, and its tests pass**

| Part | What the tests try | Tests |
| --- | --- | --- |
| [Ratchet](../app/lib/core/ratchet.dart) | new keys every turn; 10,000 random packets lost, late and repeated; changed and foreign packets; stolen keys; both writing at once | [26](../app/test/ratchet_test.dart) |
| [IDs](../app/lib/core/crypto.dart) and starts (3.0.0) | both signatures needed, at the server and in person; signatures equal to those of another library, bit for bit; keys that do not belong to the ID; a server that hands out another card; two who start at once; nine false starts by somebody who broke Ed25519; no words before it is certain who came | [7](../app/test/starts_test.dart), [ratchet](../app/test/ratchet_test.dart), [server](../server/test/server.test.js) |
| Quiet answers (3.0.0) | new keys also for whoever only reads, in groups and with "Delivered" off; no answers to answers | [in here](../app/test/starts_test.dart) |
| [A mailbox for each friend](../app/lib/core/mailbox.dart) | the server is never told which ones are one phone; a swapped key gets nobody; a link works once; restarts; 60 mailboxes on one phone | [11](../app/test/mailbox_test.dart) |
| [Groups](../app/lib/core/groups.dart) | admins, links, removing, leaving, coming back, being away, two who start at the same moment | [18 over the network](../app/test/group_chat_test.dart), more for [the rules](../app/test/groups_test.dart) and [the screens](../app/test/group_screens_test.dart) |
| Attacks | broken keys, floods, full mailboxes, curious strangers | [in here](../app/test/loopholes_test.dart) |
| Trouble on the way | lost answers, server errors, blocking while offline | [in here](../app/test/hidden_sender_test.dart) |
| Disappearing messages | [24 hours, 7 days or never](../app/lib/core/ageing.dart) for each chat, only admins in groups, a changed clock, restarts | [in here](../app/test/ageing_test.dart) |
| ["Nudge is starting fresh"](../app/lib/splash/fresh_start_screen.dart) | nothing is deleted before you tap; name, picture, theme and packs stay; a phone that dies halfway | [5](../app/test/fresh_start_test.dart) |
| [Server](../server/src) | who gets in, what it stores, limits, sleeping phones | 35 on Node, 25 on local Cloudflare |
| Equal sizes (2.0.1) | texts, reactions, receipts, theme, name and time changes, group messages and lists: all exactly 4,096 bytes; voice of any length in equal pieces; what is too long is refused | [in here](../app/test/hidden_sender_test.dart) and [here](../app/test/ratchet_test.dart) |
| Two switches (2.0.1) | "Delivered" off: everything else goes on as before, also expiry, reconnecting and "seen"; names and messages hidden in notifications | [in here](../app/test/hidden_sender_test.dart), and on the emulator |
| Names per friend (2.1.0) | a friend or group with its own name and picture never hears the usual one, also after a profile change; the dice; the screens in every theme | [names](../app/test/names_test.dart), [screens](../app/test/name_screens_test.dart) |
| Privacy checks (2.1.0) | no name, role, group name or text reaches the server; mail is gone once confirmed; newcomers do not hear the names of people who left | [privacy](../app/test/privacy_test.dart), [groups](../app/test/groups_test.dart) |
| Old first packets | the server hands them over again, between members, to an open group link, and after somebody was removed: nothing changes, and nobody comes back in | [group chat](../app/test/group_chat_test.dart) |
| Removed stays removed (2.1.1) | an admin whose phone was off for more than three days no longer brings back somebody who was removed, or an old key; 1,000 random rounds with lost lists | [rules](../app/test/groups_test.dart), [group chat](../app/test/group_chat_test.dart), [admin who was away](../app/test/stale_owner_test.dart) |
| Who starts in a group (2.2.0) | somebody with a member's Ed25519 key gets nowhere; leaving and removing while the other phone is off; restarts; the note on the screen | [group chat](../app/test/group_chat_test.dart), [ratchet](../app/test/ratchet_test.dart), [screen](../app/test/group_screens_test.dart) |
| Links end after 24 hours (2.1.1) | opened in time while this phone was off, opened too late, the app left open, a code on the screen | [7](../app/test/link_expiry_test.dart) |
| What the chat notices (2.2.0) | a server that throws messages away; a copied phone that writes; different texts for different members; an admin who gives out false keys; a new waiting key every week; no false alarms after restarts and lost connections | [missing](../app/test/missing_test.dart), [group chat](../app/test/group_chat_test.dart), [rules](../app/test/groups_test.dart) |
| [Hide my IP address](../app/lib/core/road.dart) (2.2.0) | with the switch on, every connection comes out of Tor, and each mailbox and friend has a path of its own; without Tor nothing leaves the phone; quick switching; other apps cannot use the tunnel; web pages take it by a door only they can open; a first start never goes directly | [10](../app/test/road_test.dart), and on the emulator |
| One order for everybody (2.3.0) | a message that was stuck while others wrote; one member who gets it late; clocks that are hours wrong; restarts; locked chats; random failures on three phones | [6](../app/test/order_test.dart), [locked chats](../app/test/vault_test.dart), [screen](../app/test/app_test.dart) |
| [Battery report](../app/lib/core/battery.dart) | a row every half hour, restarts, a month at most, locked on the phone, no IDs in it, added up for the page in Advanced settings | [7](../app/test/battery_test.dart) |

The whole app suite is 617 tests, and all of them pass. There were 770 before three of the six themes were removed, because every theme is tested on every screen. They run on a computer, with a real server and real connections.

**Tried on an Android emulator**

- 3.0.2 over the released 3.0.1, without a network: the name stayed, "Hacker light" became Hacker with Light chosen in Profile, and Dark changed the app at once. A test build took five of eight picked zips of 21 MB each and left three out, took a zip opened from outside with the app open and closed, and followed the phone into dark.
- The released 3.0.0 with the live server and the real Tor: a new friend by link and messages both ways, with connections to Tor only. The released 2.3.0 offered the update, installed it from inside the app and started afresh.
- 3.0.0 over 2.3.0, with a test server: old chats went only after the tap, and the name stayed. Tor was on. Without a network nothing reached the server, and the app said that Tor cannot get through. With Tor off: a friend by link, texts both ways, one that came while the app was closed, a group, and the code in person on the screen. The scanning itself was only tested on the computer.
- 2.3.0 installed over the released 2.2.0, with the live server: the chat, a friend request that was still open and a waiting message stayed, a removed theme became Bubble, and 2.3.0 and 2.2.0 wrote to each other.
- The order of messages (2.3.0): one phone wrote without a network, the other wrote two more, and then the network came back. Both showed the stuck message last.
- "Hide my IP address" with the real Tor and the live server: a link, a new friend and messages both ways; the network off and on again; a restart; off again. While it was on, the phone had connections to Tor only, and none to the server.
- Web pages with the real Tor, on Android 12 only: the Tor Project's own check page, YouTube, GIPHY and Wikipedia loaded through it. A call from a page (WebRTC, also from a frame made by a script) found no address, no UDP left the app, and no name was looked up on the phone. The first try failed two of these: the call told the real address and Android looked up `i.ytimg.com` past the proxy. So the kernel now refuses UDP to the app, and Android looks up no names for it while the switch is on.
- Updating from 1.5.0, also from inside the app and with the live server: the old chats went only after the tap, and the name stayed.
- Adding a friend by link, writing both ways, changing the time to 7 days on both phones.
- Making a group, joining it, writing both ways.
- 2.2.0 installed over the released 2.1.1, with the live server: the chat stayed, a message that waited arrived, and both went on writing in it.
- Before that, a build of it over 2.1.1 with a test server, which still had the forms for older versions: chats, a group and a waiting message stayed. A message that the server threw away was noticed, both phones showed the same group code, and a copied phone that wrote set off the notice.
- 2.1.1 installed over the released 2.1.0, with the live server: the chat and the group stayed, and both went on writing in each.
- 2.1.0 installed over the released 2.0.1, with the live server: the chat stayed, a message that waited arrived, and both went on writing in it. A friend who was added with a rolled name sees only that name. The group sees another one.
- 2.0.1 with 2.0.0, over the live server: the published 2.0.0 with an updated friend (texts, a voice, a reaction, a group), then updating it while mail was waiting, and an updated phone adding a friend who still has 2.0.0. Nothing was lost, and chats, friends and the group stayed.
- Mail while the app was in the background, and while it was stopped. Nothing stayed on the server afterwards.
- The new icon and screens in the six themes there were then, and their opposites.

**What 30 friends cost**

| | Measured |
| --- | --- |
| Connecting all 30 again, after the network changed | 0.18 s on this computer, 281 KB. It was 69 KB before 3.0.0, with the shorter keys |
| Doing nothing, on the screen | 6 packets a minute, as in 1.5.0, and every 4 minutes one round to all 30 |
| Doing nothing, in the background | a third of that: the connection is checked once a minute. After a silent break of the network it can take up to two minutes to notice |
| A day of doing nothing, with the headers of the network | about 3 MB, worked out from the above. 1.5.0 needs about 1 MB |

Battery has not been measured. Each phone now notes every half hour what Nudge used, by Android's own count: processor, mobile radio, data, connections, how full the battery is, and whether Tor was on. It keeps a month. Nothing is sent by itself. **Profile, Advanced settings, Battery report** shows the totals on the phone, and its share button makes a file to send. It has the kind of phone in it and counts of connections and packets, and no names, IDs, messages or dates.

**Missing**

| Part | State |
| --- | --- |
| A run on a real Android phone | not done |
| Battery | the report is built in, the numbers from real phones are missing |
| Trial with a few people before the release | skipped: 2.0.0 went to everybody on 28 December 2026 |

**Found on the way and fixed**

- Closing the connection while a new chat was being saved could lose the keys of that chat.
- In about half of all pairs, somebody new in a group could not write to a member who was away until that member came back.
- When the last admin left, a member could miss the group's new secret for a while.
- The first packets named their sender in a seal that a quantum computer could open one day.
- A server that people run themselves asked every connection for a sign of life twice a minute. With 30 friends that was 120 packets a minute. Now it asks only phones that say nothing.
- A friend whose mailbox was lost while being saved would have been waited for without end. The chat now says that the link no longer works.

## How the ratchet works

It is Signal's [double ratchet with header encryption](https://signal.org/docs/specifications/doubleratchet/), with X-Wing where Diffie-Hellman would be. X-Wing is ML-KEM-768 and X25519 in one, so both have to be broken. libsodium has it already.

1. **The link.** It has the ID of a new mailbox, a key to put mail in, a one-time secret, and the fingerprint of a public key that waits in the mailbox. Beside that key waits the card of the ID, locked with the secret.
2. **The start.** Your friend's phone fetches both and checks them, so the server cannot swap them. Then it makes a secret that only this public key can open. The first keys come from that, the secret in the link and both IDs. The first packets bring your friend's card and check key.
3. **The check.** Your phone answers at once, with an empty packet that only the owner of that check key can open. Your friend's phone answers that. Only then does your phone say a word, so nobody can start under somebody else's ID.
4. **Every message** has its own key, made from the one before by a step that cannot be undone, and deleted after use.
5. **Every turn.** The first message in the other direction carries a new secret and a new public key. Everything after it depends on them.

6. **A quiet answer.** Somebody who only reads never takes a turn, and a thief who copied the keys once could go on reading. So the phone sends an empty packet after half an hour to two hours. It does not say what was read, only that the phone was on.

```
Anu   ── message, message ──────────►  Ben      keys 1
Anu   ◄── new secret + new public key  Ben      keys 2
Anu   ── new secret + new public key ► Ben      keys 3
```

Each message of a turn repeats the turn's public key and secret, so any of them may be lost or late. When both write at once, each side stays on its own turn and nothing clashes.

No message is signed. Your friend knows a message is from you because only the two of you have the key. For the same reason they could have made it up, so it proves nothing to others.

### What an ID is

Three public keys stand behind each ID, and each friend and group sees another one:

| Key | For |
| --- | --- |
| Ed25519 and ML-DSA-65 | signing in at the server, and the code you scan in person. Both signatures have to be good, so both would have to be broken |
| X-Wing | the check at the start |

The card has the first key and the hashes of the other two. The ID is the hash of the card, so nobody can swap one of the keys. More in [post-quantum.md](post-quantum.md).

**The code in person.** An ML-DSA signature is too long for a code on the screen. So that half goes through the chat, and the code has its fingerprint. If you scan faster than it arrives, the app says "Almost there" and waits.

### What is in a packet

| Part | Bytes | Who can read it |
| --- | --- | --- |
| Version and kind | 2 | the friend, inside the outer seal |
| Header: counters, public key, secret | 2384 | the friend |
| In the first packets, the sender's card and check key | 1328 | whoever made the link |
| In the answer to them, the check | 1120 | whoever started |
| Message, filled up, and a tag | the rest | the friend |
| The outer seal | 48 | |

Together that is exactly 4,096 bytes for nearly everything. What does not fit takes 8,192 or 16,384 instead. Every piece of a voice message, photo or sticker takes 45,056, also the last one. So the server sees how many pieces there are, and not how long a text is or whether it is a text at all.

## A mailbox for each friend

Every invite link makes a new ID with a mailbox of its own. The phone that opens the link makes one too, and so does everybody in every group.

- **Friends** who compare your ID find two different ones.
- **The server** is never told that two mailboxes belong to one phone. Each has its own connection and its own keys.
- **Mail is handed in without signing in.** The server gets the mailbox and the key to it, never a sender.
- **A link works once, and for 24 hours.** After the first answer the mailbox takes mail from that friend only. A code on the screen has no time limit.
- **Block or delete** a friend and that mailbox is gone. Nobody else notices.

## Groups

A group message is the same message sent to each member through the ratchet the two phones have. There are no group keys for messages, and the server keeps no list of groups or members. SimpleX does it this way too.

- **Admins** add and remove people, rename the group and make other admins. When the last admin leaves, the member who has been there longest becomes one.
- **Adding** a friend sends them a link for one person. They choose to join.
- **The group link** lets anybody in who has it. It changes when somebody leaves or is removed, and an admin can turn it off.
- **A shared secret** lets two members who never met start their ratchet. It protects no message, and changes when somebody leaves or is removed.
- **Protection:** that of a private chat, for every pair. Two groups cannot compare members.
- **Who starts (2.2.0):** when two members write to each other for the first time, the phone that answers checks the other one with the quantum-safe key behind its ID. If both start at once, or somebody makes false starts, they all stay side by side until it is clear which one is real. Until that is done, a message shows "Not confirmed yet" in front of its time, and goodbyes, lists, reactions and deletions wait. A phone that leaves or removes somebody stays reachable until the check is answered, for four days at most.
- **Comparing the group (2.2.0):** an admin with a changed app could give two members false keys for each other and sit between them. "Compare the group" on the group page has a code to scan and 60 digits to read out. They are the same on two phones only if both have the same people with the same keys.
- **Different texts (2.2.0):** every group message carries short fingerprints of the last six messages its writer got from others. If yours is different, the chat says who wrote it and who has another version. It cannot say which of the two is wrong. Members learn from this what others have received.
- **The key that others start with (2.2.0):** every phone makes a new one each week, tells the members through their ratchets, and deletes the old one four days later.
- **Admins among each other (2.2.0):** an admin can only change or remove another admin who came after them. So two of them can never do it to each other at the same moment. The one who made the group stays an admin until they leave.
- **Who wrote it:** every message ID is bound to its writer. A member cannot write, edit or delete as somebody else.
- **Cost:** a text to 9 others is about 36 KB, and a picture goes out 9 times. The limit is 32 people.

## The order of messages

Every phone shows a chat in the same order, also when a message was stuck.

- **When it leaves counts,** not when it was written. The phone writes that moment into the message, encrypted, so the server does not see it.
- **An answer is always below what it answers,** also when a clock is wrong: a message goes below everything its writer already had.
- **While it is stuck,** it waits at the bottom of the writer's own chat and shows that it was not sent.
- **In a group** all members get the same place. If somebody gets a message hours later, it goes where the others have it, and the chat says "A message came late". A tap leads to it.
- **A time that cannot be true** is ignored: more than 10 minutes ahead, or more than 4 days back. The message then goes to the bottom.

| | Order by | A stuck message can stand elsewhere for others |
| --- | --- | --- |
| Nudge | when it left, below all that its writer had | no, but see the known limits |
| Signal (Android) | when it arrived on each phone | yes |
| SimpleX | when it arrived, in groups the server's time | yes, between two people |
| Session | when it was written | no, but it can appear above newer ones unnoticed |
| WhatsApp | the server, by a paper from 2018 | not known |

## Known limits

These come with the design. They are not on the list of missing parts.

- **Network addresses.** The server sees them, and when each mailbox is used. From that it can guess which mailboxes are one phone and who is talking. It is only never told. **Hide my IP address** sends everything through Tor, and the server sees another address for each mailbox. Since 3.0.0 it is on from the start, and you can turn it off above your chats. If Tor cannot get through, the app says so and stays offline until you turn it off. It does not hide when a mailbox is used, so mailboxes that come and go together can still be guessed to be one phone. Whoever runs your network can see that you use Tor. Web pages and videos go through it too, each visit by a path of its own; where Android's web view is too old for that, and for the phone's own browser, Nudge asks first. Some websites refuse visitors from Tor. Messages take about half a second, sometimes a few, and battery is not measured.
- **Quiet answers** tell the server and your friend's phone that yours was on, some time after a message came.
- **What is not post-quantum.** The outer seal, which hides only which kind of packet it is, is X25519. So is the connection to the server and to Tor. Updates and the sticker catalog are signed with Ed25519 alone.
- **Size.** A short text is 4 KB, of which 2.4 KB are keys and the rest is filling. A voice message of a second is 45 KB, as much as one that fills a whole piece.
- **What sizes still say.** Texts of more than about 1,400 letters, and the lists of larger groups, take a bigger step. Voice, photos and stickers from your own packs look different from texts. Typing, "here" and "gone" are marked as not worth keeping, so the server knows which those are.
- **Groups can be guessed.** The server is not told about them, but a group's mailbox has 32 keys where a friend's has one or two, and one phone sends to several mailboxes at once.
- **An admin can miss that somebody left.** If no other admin knows of it, that admin still sees them in the group. Their phone asks: "Meena says that Ravi is out. Remove?" Nobody is removed only because a member says so.
- **Roles can stay different** if an admin loses the role at the moment they take it from somebody else. The admin who has been there longest can settle it by changing that role again.
- **"Delivered"** answers most messages within a second, and that helps the server to guess who is talking. It can be turned off in Privacy.
- **More connections.** One for each friend and group, which costs some battery and data.
- **The link is a key.** Whoever gets it first can use it, so send it over something you trust, or show it as a code.
- **A copied phone.** Somebody who copied everything once and only listens is out after one exchange. Somebody who also writes takes the owner's place, and no ratchet prevents that. Both sides are told once things arrive that do not fit, and can start again with a new link. In a group only a missing message is noticed.
- **Missing messages.** Every message names the one before it, and the chat says when one is missing. If the server holds back everything from then on, nobody is told.
- **Three days.** The server keeps mail that long.
- **The writer's phone names the place.** A changed app can put a message up to 4 days back. The chat then points at it as one that came late, and cannot tell the difference.
- **Disappearing messages** go from both phones, but a friend can take a screenshot or use a changed app. Hidden chats that are locked are cleaned when you open them next.
- **Groups:**
  - Somebody with a quantum computer and the group's secret can make false starts in a member's name. What they write stays marked, they cannot read yours, and the real member still gets through. Without a pause, they could delay that member.
  - Joining waits until the phone of the person who made the link is on.
  - The key that others start with waits for up to 11 days. Somebody who steals it in that time, with your phone's other keys, can open what a new member wrote before your phone first answered.
  - A member with a changed app can still send different texts to different people. It only shows once one of them writes something, and not for what is inside photos, stickers and voice messages.
  - If two admins change the same thing at once, the later change counts. When that is a tie, removing somebody wins.
  - No typing, online or seen marks. Photos as profile pictures show as a drawn face.
- **Our own code.** The building blocks are standard, and the way they are put together follows published work.

## Ten scenarios

One point if the app holds, half if it holds partly. "Nudge 2.0" is Nudge with this ratchet. Others are judged by what they had published by December 2026, and partly by common knowledge about them.

| What happens | SimpleX | Signal | WhatsApp | Session | Nudge 1.5.0 | Nudge 2.0 |
| --- | --- | --- | --- | --- | --- | --- |
| The server is hacked: are messages safe? | 1 | 1 | 1 | 1 | 1 | 1 |
| Keys are stolen: are old messages safe? | 1 | 1 | 1 | 0 | 1 | 1 |
| Keys are stolen once: does the chat heal? | 1 | 1 | 1 | 0 | 1 | 1 |
| Recorded now, quantum computer later | 1 | 1 | ½ | 0 | 1 | 1 |
| The same, and keys were stolen too | 1 | 1 | 0, not stated | 0 | ½ | 1 |
| Nobody can prove that you wrote it | 1 | 1 | 1 | 0 | 0 | 1 |
| The server is not told who writes | 1 | ½ | 0 | 1 | ½ | 1 |
| Recorded mail never shows the writer, even to a quantum computer | 1 | 0 | 0 | 0 | 0 | 1 |
| No phone number | 1 | 0 | 0 | 1 | 1 | 1 |
| No permanent ID | 1 | 0 | 0 | 0 | 0 | 1 |
| **Of 10** | **10** | **6½** | **4½** | **3** | **6** | **10** |

10 out of 10 is about these ten scenarios and nothing else. It does not say that Nudge is safer than an app with fewer points, or as proven as SimpleX and Signal, which many people have used and examined for years.

Not scored: IP addresses and outside reviews.

The stolen-key rows were tried for Nudge. A thief took one phone's keys in the middle of 120 messages. Of the 60 before, the quantum lock in 1.5.0 gave up 60 and the ratchet none. Of the 60 after, 40 and none.

## Elegance

How much a design does with how few parts. Two points for each question. We chose the questions and gave the points, so this is an opinion, unlike the scenarios above. It says nothing about which app is safer. "Nudge 2.0" is Nudge with this ratchet and with groups.

| | SimpleX | Signal | WhatsApp | Session | Nudge 1.5.0 | Nudge 2.0 |
| --- | --- | --- | --- | --- | --- | --- |
| One kind of key exchange, not two side by side | 1 | 0 | 1, not stated | 2 | 0 | 2 |
| One rule for new keys: every turn | 2 | 1 | 1 | 0 | 1 | 2 |
| Groups work like private chats | 2 | 0 | 0 | 0 | 0, has none | 2 |
| Messages stay small | 0 | 2 | 2 | 2 | 2 | 1 |
| One short thing to share | 1 | 2 | 2 | 2 | 2 | 1 |
| **Of 10** | **6** | **5** | **6** | **6** | **5** | **8** |

Session gets its points for being simple, and pays for it in the scenarios. Nudge loses one for the 4 KB of each message, and one because its link has grown to 128 characters.

SimpleX's keys take about as much, but it fills every message up to about 16 KB. That hides how long a text is. Nudge fills every ordinary message up to 4 KB, for the same reason. Signal sends its quantum-safe keys in small pieces over many messages, so its messages stay smallest.
