# Streams a dataset to a companion service as NDJSON, one record on each line, as the user
# whose session its token belongs to. Not an ApplicationController: it reads no session
# cookie, so there is none to borrow or to require.
class FusionRails::DatasetsController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  use FusionRails::Dataset::OneAtATime

  before_action :authenticate_companion_service

  def show
    dataset_class = FusionRails::Dataset.find_by_name(params[:name])
    return head(:not_found) unless dataset_class

    dataset = dataset_class.new(Current.user)
    # An empty answer would read as a report with no data.
    return head(:forbidden) unless dataset.readable?

    response.headers.merge!("content-type" => "application/x-ndjson", "cache-control" => "no-store")
    self.response_body = lines_of(dataset, record_read)
  end

  private
    def authenticate_companion_service
      @access_token = authenticate_with_http_token { |token, _options| Session::AccessToken.find_by_token(token) }
      return request_http_token_authentication unless @access_token

      Current.session = @access_token.session
    end

    # Before the first record leaves, so a read that stops early is on record too.
    def record_read
      DatasetRead.create!(dataset_name: params[:name], user: Current.user, report: params[:report].presence,
        companion_service_name: @access_token.companion_service_name)
    end

    # The last line counts the records. A response that stopped early has none, which is how
    # the service knows.
    def lines_of(dataset, read)
      Enumerator.new do |lines|
        count = 0
        dataset.each_batch do |rows|
          lines << rows.map { "#{ActiveSupport::JSON.encode(it)}\n" }.join
          count += rows.size
        end
        lines << "#{ActiveSupport::JSON.encode(records_count: count)}\n"
        read.update!(records_count: count)
      end
    end
end
