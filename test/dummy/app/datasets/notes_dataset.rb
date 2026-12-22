# Each reader's own notes.
class NotesDataset < ApplicationDataset
  records Note
  columns :id, :name, :product_id
end
