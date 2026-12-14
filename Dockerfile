# -*- mode: dockerfile; coding: utf-8 -*-
# Every stable Scheme that nuance supports on Debian (amd64), with a C
# compiler but without the other build dependencies.
#
#   docker build -t nuance .

FROM debian:stable AS build
ENV DEBIAN_FRONTEND=noninteractive NUANCE_PREFIX=/opt/nuance
ARG NUANCE_COMMIT=unknown
COPY . /src
# The shims point at /usr/local/bin/nuance, so install with it already.
RUN cd /src && sh tools/bundle.sh /usr/local/bin/nuance && sh docker/build.sh

FROM debian:stable-slim
ENV NUANCE_PREFIX=/opt/nuance
ENV PATH=/opt/nuance/bin:$PATH
COPY --from=build /usr/local/bin/nuance /usr/local/bin/nuance
COPY --from=build /opt/nuance /opt/nuance
COPY docker/runtime.sh /tmp/runtime.sh
RUN DEBIAN_FRONTEND=noninteractive sh /tmp/runtime.sh && rm /tmp/runtime.sh
WORKDIR /work
CMD ["/bin/bash"]
