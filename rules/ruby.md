---
paths: app/**, lib/**, test/**
---

# Ruby: Rails rules

## Order methods in the order they are called

Put class methods first, then public methods with `initialize` at the top, then private methods. In each group, put a method above the methods it calls, in the order it calls them. ([Fizzy's style guide: "Methods ordering", "Invocation order"](https://github.com/basecamp/fizzy/blob/main/STYLE.md#invocation-order))

## Prefer an expanded conditional; a guard clause only at the start

Prefer `if` and `else` to a guard clause. A guard clause is fine at the start of a method whose body is several lines. ([Fizzy's style guide: "Conditional returns"](https://github.com/basecamp/fizzy/blob/main/STYLE.md#conditional-returns))

```ruby
# Good
def due_on
  if payment_terms.present?
    issued_on + payment_terms.days
  else
    issued_on
  end
end

# BAD, DO NOT DO THIS
def due_on
  return issued_on unless payment_terms.present?
  issued_on + payment_terms.days
end
```
