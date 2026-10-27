module ApplicationHelper
  # "3 hours ago", with the exact time on hover.
  def relative_time(datetime)
    return "" unless datetime
    tag.time "#{time_ago_in_words(datetime)} ago", datetime: datetime.iso8601, title: datetime.strftime("%-d %b %Y %H:%M")
  end

  # Gravatar answers an address it has no picture for with a transparent image, so the
  # initials beneath show through.
  def avatar_for(user, size: 32)
    email = user.email_address
    hash = Digest::MD5.hexdigest(email)
    gravatar_url = "https://www.gravatar.com/avatar/#{hash}?s=#{size * 2}&d=blank"
    initials = user.respond_to?(:initials) ? user.initials : email[0].upcase

    tag.div(class: "avatar avatar-placeholder") do
      tag.div(class: "bg-neutral text-neutral-content w-8 h-8 rounded-full relative overflow-hidden") do
        tag.span(initials, class: "text-xs") +
        tag.img(src: gravatar_url, alt: "", class: "absolute inset-0 w-full h-full rounded-full object-cover", loading: "lazy")
      end
    end
  end
end
