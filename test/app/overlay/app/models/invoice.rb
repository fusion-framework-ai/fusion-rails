# The generated application has no model of its own, so the harness adds this one:
# a record with a page and a Comments tab, for the system tests of comments, and
# an Invoice lines tab that loads a nested index, for the system tests of search, of
# paging and of Table and Card view. Its status is an enum, so its index has a
# filter, for the system test of filtering. It is offered over MCP, for the test of
# a client's tools in a generated application.
class Invoice < ApplicationRecord
  include Commentable

  has_many :invoice_lines, dependent: :destroy

  enum :status, { draft: 0, sent: 1 }, default: :draft

  policy everything: :member
  has_auto_controller mcp: :read_write
end
