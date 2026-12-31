# Diagnostics

If NorthTrace crashes or stops responding, macOS can give NorthTrace a short technical report
about it. NorthTrace keeps these reports on your Mac so you can send them with a bug report if
you want to. Nothing is ever sent anywhere unless you send it yourself.

## Where to find them

Choose **NorthTrace ▸ Settings…** (⌘,) and click **Diagnostics**. Each report shows what it
holds (for example "1 crash and 2 hangs") and when it arrived.

There are two kinds:

- **Problem Report**: crashes, hangs, and times NorthTrace used too much of the processor or
  wrote too much to disk.
- **Daily Report**: how NorthTrace performed over a day, such as how much memory and processor time it used.

macOS sends reports about once a day, so a crash can take a day to show up. If the list is
empty, nothing has gone wrong yet.

## Sharing them

Click **Export Diagnostics…** and choose where to save the file. It's a plain text (JSON) file
with technical details about NorthTrace and your Mac. Share it only with people you trust.

## Removing them

Click **Clear Diagnostics**. NorthTrace asks first. NorthTrace keeps the newest 100 reports
and removes older ones by itself, so you never need to clear them.
