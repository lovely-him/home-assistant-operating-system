#!/bin/sh
set -e

# Make sure we can talk to the Docker daemon
echo "Waiting for Docker daemon..."
while ! docker version 2> /dev/null > /dev/null; do
	sleep 1
done

# Install Supervisor, plug-ins and landing page
echo "Loading container images..."

# Make sure to order images by size (largest first)
# It seems docker load requires space during operation
# shellcheck disable=SC2045
for image in $(ls -S /build/images/*.tar); do
	echo "Loading ${image}..."
	loaded=$(docker load --input "${image}")
	echo "${loaded}"

	# Resolve the image name that was loaded from the archive. Some archives
	# contain multiple images, so take the first one that was reported.
	image_name=$(printf '%s\n' "${loaded}" | sed -n 's/^Loaded image: //p' | head -n1)
	if [ -z "${image_name}" ]; then
		image_name=$(printf '%s\n' "${loaded}" | sed -n 's/^Loaded image ID: //p' | head -n1)
	fi

	if [ -n "${image_name}" ]; then
		# Force a full unpack while we are still on the build host. The
		# pre-loaded containerd snapshot state is not always trusted by the
		# runtime Docker; without this, the first boot has to re-unpack large
		# images (e.g. Home Assistant Core) on the device, causing multi-minute
		# startup delays or one-off layer extraction failures (UtimesNanoAt
		# ENOENT).
		#
		# Use "docker create" + "docker rm" instead of "docker run": creating a
		# container triggers the unpack without executing the entrypoint, so it
		# also works for scratch/minimal images (e.g. hassio-observer) that do
		# not ship /bin/true or a shell.
		echo "Pre-warming (force unpack): ${image_name}"
		container_id=$(docker create "${image_name}")
		docker rm "${container_id}" >/dev/null
	else
		echo "WARN: could not resolve image name from: ${loaded}"
	fi
done

# Tag the Supervisor how the OS expects it to be tagged
supervisor=$(docker images --filter "label=io.hass.type=supervisor" --quiet)
arch=$(docker inspect --format '{{ index .Config.Labels "io.hass.arch" }}' "${supervisor}")
docker tag "${supervisor}" "ghcr.io/home-assistant/${arch}-hassio-supervisor:latest"
