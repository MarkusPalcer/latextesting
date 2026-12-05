FROM texlive/texlive:latest

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        git \
        latexmk \
        libssl-dev \
        rake \
        ruby-dev \
    && rm -rf /var/lib/apt/lists/*

RUN ruby -rrubygems -e 'abort("Ruby 3.2 or newer is required") unless Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.2")'

RUN gem install bundler -v 4.0.22 --no-document \
    && chown -R texlive:texlive "$(ruby -e 'print Gem.dir')"

WORKDIR /workspaces/latextesting
USER texlive
