# User journeys

Show how people experience the steps of something they do, and where it goes badly.

## Overview

A user journey is a document of the `composition` language with a `journey` in place of a `profile`. Like a
data table, it is not one of the 29 R0 profiles.

```json
{ "schemaVersion": 1,
  "journey": {
    "title": "A visit to the library",
    "steps": [
      { "section": "Arrive", "step": "Find the entrance", "score": 2, "actors": ["Visitor"] },
      { "section": "Arrive", "step": "Get a library card", "score": 4, "actors": ["Visitor", "Librarian"] },
      { "section": "Borrow", "step": "Pick two novels", "score": 5, "actors": ["Visitor"] },
      { "section": "Borrow", "step": "Check out", "score": 3, "actors": ["Visitor"] } ] },
  "frame": { "width": 640, "height": 360, "unit": "pt", "padding": 16 } }
```

The steps stand from left to right below their phase. The height of a face, its mouth and its color all show
the stated score. A step is at least 112 points wide. Steps that do not fit beside each other continue in a
further band, whose heading names the phase again. A long name of a phase takes several lines, and the faces start below it.

### Journey

| Key | Value |
| --- | --- |
| `title` | Optional text above the journey. |
| `locale` | Optional BCP 47 tag. German and French journeys name the ends of the scale in their language. |
| `steps` | 1 to 200 steps, from first to last. |

### Steps

| Key | Value |
| --- | --- |
| `section` | The phase. The steps of a phase follow one another. |
| `step` | What people do. A phase has each step once. |
| `score` | How it felt, a whole number from 1 (bad) to 5 (good). |
| `actors` | Optional, 1 to 12 people who take part. |

A score outside the scale, a phase in two places and an unknown key are errors with their JSON pointer.
