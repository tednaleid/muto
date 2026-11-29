# Word captions from YouTube

Muto imports YouTube's json3 captions as one caption for each word (F12 in [REQUIREMENTS.md](./REQUIREMENTS.md)). How well the words line up with the speech depends on which of YouTube's caption tracks the file came from.

## Which track to fetch

A video with automatic captions has two English tracks:

| Track | Name on YouTube | Words | Word times |
|---|---|---|---|
| `en-orig` | English (Original) | What the speech recognition heard, with its "uh"s | Each word's own time, to a tenth of a second |
| `en` | English | Reworded by YouTube | Each line's length divided evenly among its words |

Fetch `en-orig`. The `en` track imports without complaint, but its words differ from what is said and drift by up to a few hundred milliseconds within each line.

A video whose captions were uploaded by its maker has those under the plain language code, and they usually have a time for each phrase only.

## Fetching it

With [yt-dlp](https://github.com/yt-dlp/yt-dlp):

```
yt-dlp --skip-download --write-auto-subs --sub-format json3 --sub-langs en-orig -o "NAME.%(ext)s" URL
```

This writes `NAME.en-orig.json3`. Name the video `NAME.mp4` in the same folder, and opening the json3 file in Muto opens the video and imports the words.

YouTube often refuses the caption request with "HTTP Error 429" unless it comes from a signed-in browser. Adding `--cookies-from-browser firefox` (or another browser) makes the request with that browser's YouTube session.

`yt-dlp --skip-download --list-subs URL` lists the tracks a video has.

## Telling the tracks apart

In a json3 file each line of captions is an event with `segs`, and each word in it has a `tOffsetMs` from the line's start. In the `en` track the offsets within a line go up by the same amount each time (0, 289, 578, 867); in `en-orig` they do not (0, 500, 800, 1300).

## Other formats

The files YouTube calls srv1, and the SRT and "TTML" files that downloaders make from it, have a time for each line only. Their lines overlap, since YouTube shows two rolling lines at once.
