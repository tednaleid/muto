# Muto

Muto turns part of a video or an existing animation into an edited animated image. This glossary fixes the words used for the edit, its timelines and its geometry.

## Language

### The edit

**Source**:
The media file being edited. A project has exactly one.
_Avoid_: Input, document

**Project**:
The complete edit of one source.
_Avoid_: Document, session

**Render plan**:
The ordered list of output frames derived from a project and the facts about its source.
_Avoid_: Timeline, frame list

### Time

**Segment**:
One kept range of source time.
_Avoid_: Keep range, kept range, clip

**Cut**:
A removed range of source time: between two segments, before the first, or after the last. Two segments that touch have no cut between them.

**Split**:
Dividing one segment into two at a single time, removing nothing.
_Avoid_: Cut, blade (blade is the name of the tool only)

**Trim**:
Moving one edge of a segment.

**Source time**:
A position in seconds on the source's own timeline. It is the only kind of time a project stores.

**Edited time**:
A position along the segments laid end to end.

**Output time**:
Edited time divided by the speed.

### Space

**Crop**:
The fixed rectangle of the source frame that the project uses.

**Viewport**:
The part of the crop shown in one output frame.
_Avoid_: Zoom rect

**Zoom region**:
A range of source time with a target viewport.

**Caption**:
Text drawn over the output for a range of source time.
_Avoid_: Text overlay, title

**Caption style**:
The position, size and colour that every caption has unless it sets its own.
_Avoid_: Default style, theme
