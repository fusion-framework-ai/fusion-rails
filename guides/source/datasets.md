# Datasets

A dataset gives a [companion service](users_and_access_control.md#signing-in-to-a-companion-service), such as a reporting server, the records of one model with only the columns you list. Each user who opens a report gets the records and the values that your policies let them see.

--------------------------------------------------------------------------------

## Adding Datasets to an Application

A companion service reads datasets with the token it gets when a user signs in, so an application needs that sign-in first. Generate both, and migrate the database:

```bash
$ bin/rails generate fusion_companion_service
$ bin/rails generate fusion_dataset
$ bin/rails db:migrate
```

### Declaring a Dataset

Add a class to `app/datasets` that names a model and its columns:

```ruby
# app/datasets/invoices_dataset.rb
class InvoicesDataset < ApplicationDataset
  records Invoice, -> { where.not(status: :draft) }
  columns :id, :number, :client_id, :status, :price_after_tax, :issued_at
end
```

The class name gives the address, `/datasets/invoices.ndjson`. The scope after the model is optional.

A column is an attribute or a method that returns one value: text, a number, a date, a boolean or an amount of money. For an association, list its key, such as `client_id`, and give the clients a dataset of their own. The report joins the two.

WARNING: A policy doesn't check what a method reads from another record. A `client_name` column gives the client's name to every user who may see the invoice, including those who may not see the client.

Everything in `app/datasets` leaves the application, so have a second person review each change to that folder.

### Columns That Stop the Application from Starting

The application raises an error when it starts if a dataset names:

- a model with no [policy](users_and_access_control.md#declaring-a-policy)
- a column that the model [marks as sensitive](active_record_extensions.md#sensitive-attributes)
- a column that Active Record encrypts
- a column whose name `config.filter_parameters` matches, such as `email_address`
- an association

An alias of one of these columns is refused too. A method that returns a sensitive value is not, because Fusion can't tell what a method reads.

## Reading a Dataset

The service sends its user's token. It can name the report that needs the records, for the [log](#seeing-who-read-a-dataset):

```bash
$ curl -H "Authorization: Bearer $TOKEN" "https://app.example.com/datasets/invoices.ndjson?report=overdue-invoices"
```

The response is [NDJSON](https://github.com/ndjson/ndjson-spec), one record on each line, in the order of their ids:

```json
{"id":"01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05","number":"INV-1041","client_id":"01a10bde-615b-7d36-b371-9181112a72c6","status":"issued","price_after_tax":{"amount":"130.9","currency":"USD"},"issued_at":"2026-10-05T15:54:46.926Z"}
{"id":"01a10cc6-7d1e-7c02-9a3f-5b0c2f7e1d44","number":"INV-1042","client_id":null,"status":"issued","price_after_tax":{"amount":"75.0","currency":"USD"},"issued_at":"2026-10-06T08:12:03.114Z"}
{"records_count":2}
```

The second invoice has a client that this user may not see, so its `client_id` is `null`. A value that a field policy withholds is `null` too, and nothing marks it as different from an empty one. A record the user may not see is left out, and `records_count` doesn't count it. A decimal number is a string, so that it keeps its precision.

WARNING: The records belong to the user whose token read them. A service that keeps them, in a cache for example, must keep them for that user alone.

WARNING: Treat a response without `records_count` on its last line as a failure. The read stopped part way, and a report drawn from what arrived would be wrong without saying so.

| Status | What it means | What the service does |
| --- | --- | --- |
| 401 | The token has ended, or was never valid | Ends its session and sends the browser to sign in again |
| 403 | The user's role sees none of the model's records | Tells the user they have no access |
| 404 | There is no dataset with that name | Reports a fault in the report |
| 503 | The application is sending another dataset | Asks again after the seconds in `Retry-After` |

## Keeping Long Reads Away from Your Users

A large dataset takes seconds to send, so two limits keep the application answering its users:

- Each process of the web server sends one dataset at a time, and its other threads go on serving pages. A web server with one thread serves no pages until the read ends, so give Puma two or more.
- A read takes a query for each 1,000 records. On PostgreSQL, a query that runs for more than 30 seconds is canceled. The service gets a 500, or a response without `records_count` if records had already been sent.

If the application has a [read replica](https://guides.rubyonrails.org/active_record_multiple_databases.html), datasets read from it. Name the replica as the `reading` database, as Rails has you do for any use of one:

```ruby
# app/models/application_record.rb
class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
  connects_to database: { writing: :primary, reading: :primary_replica }
end
```

## Seeing Who Read a Dataset

Every read is kept as a `DatasetRead`, with the user, the service, the report, the number of records and the time. Open Dataset reads in the sidebar to see them. Fusion writes the read before it sends the first record and adds the number of records at the end. A read with no number is still running, or it stopped part way.

Only an administrator can open these pages, because the generated `DatasetRead` declares `policy visible_to: :admin`. [Change the policy](users_and_access_control.md#declaring-a-policy) to open them to others, such as an auditor.
