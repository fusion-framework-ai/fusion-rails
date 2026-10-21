---
paths: app/**, lib/**, test/**, db/**, config/**
---

# Code comments: Fusion rules

## Comment only what the code cannot say, in as few words as it takes

A comment says why: a constraint, a reason or a trap the code cannot show. Give the cause, not only its effect: someone who has never met the problem must understand it from the comment alone. Keep it to a line or two. Never narrate the code: a comment that restates what the next line does, or walks through the steps, is deleted. In an integration test, the comment before each step names that step of the workflow, as the testing guide asks, and is not narration. (`testing.md › Prioritize Integration Tests`)

```erb
<%# Good: says why, which the code cannot %>
<%# Turbo sends forms in the background, and a background request can't follow
    the redirect to Google's sign-in page. %>
<div data-turbo="false">

<%# BAD, DO NOT DO THIS: says what the line already says %>
<%# Wrap the button in a div with data-turbo set to false %>
<div data-turbo="false">
```

## A comment that needs to be long means the code needs to change

When the explanation runs to a paragraph, rename, extract a method or simplify until it does not. Never leave a comment that describes code since changed: fix or delete it with the change.
