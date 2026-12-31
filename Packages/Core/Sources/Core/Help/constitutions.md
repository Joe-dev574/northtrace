# Constitutions (optional, for the Dev module)

A Constitution is the set of rules a coding agent, like Grok, follows on your projects: what
you build with, how you write code, and what must never happen. You write it once; Grok reads
it every time it works on a build plan through the NorthTrace connector. If you don't build
software, you can ignore Constitutions.

## Where to find them

Choose **NorthTrace ▸ Settings…** (⌘,) and click **Constitutions**. Your Constitutions are listed
on the left; click one to edit it on the right. Changes are saved as you type.

## The four sections

- **Tech Stack**: language, frameworks, platforms and build tools.
- **Conventions**: how code is written: naming, layout, which tools to prefer.
- **Preferred Patterns**: the architecture to reach for.
- **Constraints**: hard rules that are never broken.

Short lines work best. Leave out anything obvious; include what someone new would get wrong.

## Default, your own, and Shared

- **Default** is always there. A plan that doesn't pick a Constitution follows it. You can
  rename it, but not move it to the Trash.
- **Your own**: click **+** below the list to make one for each stack you work in, for example
  "Swift and SwiftUI". Names must be different from each other.
- **Shared**: turn on **Shared** for one Constitution and it applies to every plan, read before
  the plan's own (or the Default). Only one can be Shared; turning it on for one turns it off
  for the other.

To use one on a plan, open the plan and choose it under **Plan Tree ▸ Constitution**.

## Removing one

Select it and click **−** below the list. NorthTrace asks first. Plans that followed it follow
the Default instead. It waits in the Trash for 7 days; **Edit ▸ Undo** or **Restore** in the
Trash brings it back.

Click **?** below the list for a longer guide with an example.
