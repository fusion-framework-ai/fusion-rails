# Its manager and title are withheld from some readers by the model's own policy.
class PeopleDataset < ApplicationDataset
  records Person
  columns :id, :name, :title, :organization_id, :manager_id, :created_at
end
