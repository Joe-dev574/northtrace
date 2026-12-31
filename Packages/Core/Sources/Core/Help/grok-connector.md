# Using Grok with NorthTrace

Grok can read and add to what's in NorthTrace when you ask it to: for example "What's due
today?", "Log an issue for the crash I just found", or "Add these notes to my meeting note".
This is optional. NorthTrace works the same without it.

It works with Grok in Terminal and Grok in Xcode, on this Mac only.

## Turning it on

1. Choose **NorthTrace ▸ Settings…** (⌘,) and click **Grok**.
2. Turn on **Allow Grok to Use NorthTrace**. The status changes to **On, waiting for Grok**.

Grok can reach NorthTrace only while NorthTrace is open. To stop it, turn the switch off.

## Setting up Grok

Under **Set Up Grok**, click **Copy Setup** next to **Grok**. Open Terminal, paste, and press
Return, then start a new conversation. That one setup covers Grok in Terminal and Grok in Xcode.

You only need to do this once on each Mac.

## What Grok can do

Grok can find and read your notes, tasks, projects, and (if you use the optional Dev module)
build plans, issues, decisions and releases. It can also make new ones and change them, for
example adding a task, ticking one off, or adding text to the end of a note.

- **Everything Grok changes can be undone.** Each change is one step called "Grok: …" in
  **Edit ▸ Undo** (⌘Z).
- **Grok never deletes anything for good.** At most it moves something to the Trash, where
  you can restore it.
- **Notes you're writing are safe.** If a note is open when Grok adds to it, what you typed
  is saved first, then the note shows Grok's addition.
- **Formatting and pictures are kept.** Grok won't replace the whole text of a note that has
  pictures, or formatting like headings and bold, unless you tell it that's OK.
- Grok asks you first before bigger steps, like moving a build plan to a new stage, marking
  a release as released, or moving something to the Trash.

**Recent Activity** lists what Grok has done since NorthTrace opened.

## Keeping it private

The connection stays on this Mac and needs a secret token, which is part of the setup you
copy. Don't share a setup with anyone.

If you shared one by mistake, click **Make New Token…**. Grok can't reach NorthTrace until
you copy and run the setup again.
