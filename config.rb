# Activate and configure extensions
# https://middlemanapp.com/advanced/configuration/#configuring-extensions

activate :autoprefixer do |prefix|
  prefix.browsers = "last 2 versions"
end

activate :directory_indexes

# Layouts
# https://middlemanapp.com/basics/layouts/

# Per-page layout changes
page '/*.xml', layout: false
page '/*.json', layout: false
page '/*.txt', layout: false


# Redirects are now handled by Netlify's _redirects file

# With alternative layout
# page '/path/to/file.html', layout: 'other_layout'

# Proxy pages
# https://middlemanapp.com/advanced/dynamic-pages/

# proxy(
#   '/this-page-has-no-template.html',
#   '/template-file.html',
#   locals: {
#     which_fake_page: 'Rendering a fake page with a local variable'
#   },
# )

# Helpers
# Methods defined in the helpers block are available in templates
# https://middlemanapp.com/basics/helper-methods/

# helpers do
#   def some_helper
#     'Helping'
#   end
# end

# Blog post types (note, reading, quote, image) - Added by Claude Code - 2026-12-22
helpers do
  # "December 21st, 2026"
  def ordinal_date(date)
    day = date.day
    suffix = (11..13).include?(day % 100) ? 'th' : { 1 => 'st', 2 => 'nd', 3 => 'rd' }.fetch(day % 10, 'th')
    date.strftime("%B #{day}#{suffix}, %Y")
  end

  def post_date(page)
    return page.date.to_date if page.respond_to?(:date) && page.date
    Date.parse(page.data.date.to_s) rescue nil
  end

  # Quote and image posts have no title
  def untitled_post?(page)
    %w[quote image].include?(page.data.kind.to_s)
  end

  # The title a blog post shows: its own, or for reading posts "Reading, week of <Monday>"
  def post_title(page)
    return page.data.title if page.data.title && !page.data.title.to_s.strip.empty?
    if page.data.kind.to_s == 'reading' && (date = post_date(page))
      monday = date - ((date.wday - 1) % 7)
      return "Reading, week of #{ordinal_date(monday)}"
    end
    nil
  end

  # Text for browser tabs, link previews and the feed: falls back to the quote, then the caption
  def post_display_title(page, body = nil)
    title = post_title(page)
    return title if title
    html = body || (page.respond_to?(:body) ? page.body : '')
    text = if page.data.kind.to_s == 'quote'
             html[%r{<blockquote>(.*?)</blockquote>}m, 1]
           else
             html.scan(%r{<p>(.*?)</p>}m).flatten.find { |p| p !~ /<img/ }
           end
    text = text.to_s.gsub(/<[^>]+>/, '').gsub(/\s+/, ' ').strip
    text = text[0, 80].sub(/\s+\S*\z/, '') + '…' if text.length > 80
    text.empty? ? 'Words Make Worlds' : text
  end

  # "post-quote--short" for short quotes (see below), which are set a step larger
  def quote_size_class(page, body = nil)
    return '' unless page.data.kind.to_s == 'quote'
    # Updated by Claude Code - 2026-12-23: frontmatter "size: short" or "size: regular" overrides the count;
    # otherwise quotes under 200 characters (was 140) count as short
    return ' post-quote--short' if page.data[:size].to_s == 'short'
    return '' if page.data[:size].to_s == 'regular'
    html = body || (page.respond_to?(:body) ? page.body : '')
    text = html[%r{<blockquote>(.*?)</blockquote>}m, 1].to_s.gsub(/<[^>]+>/, '').strip
    text.length < 200 ? ' post-quote--short' : ''
  end

  # Added by Claude Code - 2026-12-22: reading posts show each link's site above its title,
  # and any words after the link become the note under it. Only list items that begin with a link change.
  def reading_sources(page, html)
    return html unless page.data.kind.to_s == 'reading'
    require 'nokogiri'
    require 'uri'
    doc = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
    doc.css('li').each do |li|
      link = li.element_children.first
      next unless link && link.name == 'a' && li.children.first(2).include?(link)
      next unless li.children.take_while { |n| n != link }.all? { |n| n.text? && n.text.strip.empty? }
      host = (URI.parse(link['href'].to_s).host rescue nil).to_s.sub(/\Awww\./, '')
      rest = link.xpath('following-sibling::node()')
      unless rest.text.strip.empty?
        note = Nokogiri::XML::Node.new('span', doc)
        note['class'] = 'reading-note'
        rest.each { |n| note.add_child(n) }
        note.children.first.content = note.children.first.content.lstrip if note.children.first&.text?
        link.add_next_sibling(note)
      end
      unless host.empty?
        label = Nokogiri::XML::Node.new('span', doc)
        label['class'] = 'reading-source'
        label.content = host
        link.add_previous_sibling(label)
      end
    end
    doc.to_html
  end

  # Added by Claude Code - 2026-12-23: on a photo post's own page, a photo taller than it is wide
  # gets a "tall" class on its paragraph, so it can show wider than the height cap allows
  def tall_photos(page, html)
    return html unless page.data.kind.to_s == 'image'
    require 'nokogiri'
    require 'fastimage'
    doc = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
    doc.css('p > img').each do |img|
      src = img['src'].to_s
      next unless src.start_with?('/')
      size = FastImage.size(File.join(__dir__, 'source', src))
      img.parent['class'] = [img.parent['class'], 'tall'].compact.join(' ') if size && size[1] > size[0]
    end
    doc.to_html
  end

  # Title for any page's <title> and meta tags
  def page_title(page)
    return page.data.title if page.data.title
    return post_display_title(page) if page.data.kind
    nil
  end
end

# Build-specific configuration
# https://middlemanapp.com/advanced/configuration/#environment-specific-settings

configure :build do
   # Updated by Claude Code - 2026-12-28: the email preview stays out of the published site,
   # but the dev server can still show it (moved here from the top of the file)
   ignore 'email_preview.html'
   activate :minify_css
   activate :minify_javascript
end

# Copy _redirects file for Netlify
after_build do |builder|
  src = File.join(root, "source", "_redirects")
  dst = File.join(root, "build", "_redirects")
  FileUtils.cp(src, dst) if File.exist?(src)
end


activate :blog do |blog|
  blog.name = "the-becoming"
  blog.prefix = "the-becoming"
  blog.sources = "{title}.html"
  blog.permalink = "{title}"
  blog.layout = "layouts/newsletter"

  blog.default_extension = ".md"

  blog.new_article_template = File.expand_path('../source/the-becoming/template.yml', __FILE__)

  #blog.tag_template = "tag.html"
  #blog.calendar_template = "calendar.html"

  # Enable pagination
  #blog.paginate = true
end

activate :blog do |blog|
  blog.name = "essays"
  blog.prefix = "writing/essays"
  blog.sources = "{title}.html"
  blog.permalink = "{title}"
  blog.layout = "layouts/essays"

  blog.default_extension = ".md"

  #blog.new_article_template = File.expand_path('../source/kp/template.yml', __FILE__)

  #blog.tag_template = "tag.html"
  #blog.calendar_template = "calendar.html"

  # Enable pagination
  #blog.paginate = true
end

activate :blog do |blog|
  blog.name = "words-make-worlds"
  blog.prefix = "words-make-worlds"
  blog.sources = "{title}.html"
  blog.permalink = "{title}"
  blog.layout = "layouts/notes"

  blog.default_extension = ".md"

  #blog.new_article_template = File.expand_path('../source/kp/template.yml', __FILE__)

  #blog.tag_template = "tag.html"
  #blog.calendar_template = "calendar.html"

  # Enable pagination
  #blog.paginate = true
end

# alternate layouts
page "the-becoming/*", :layout => :newsletter
page "essays/*", :layout => :essays
page "words-make-worlds/*", :layout => :wmw
page "writing/*", :layout => :essays

# Sitemap
#set :url_root, 'http://methodandmatter.com'
#activate :search_engine_sitemap
