.PHONY: build-app-image export-images package-zip clean check-multiarch

APP_IMAGE=aurcore/data-center:latest
MARIADB_IMAGE=mariadb:10.11
REDIS_IMAGE=redis:7-alpine
VERSION=$(shell git describe --tags --abbrev=0)  # 从 Git 标签获取版本（默认 latest）
ZIP_NAME=data-center-$(VERSION).zip
INSTALL_SCRIPT=install.sh
COMPOSE_FILE=docker-compose.yaml
README=README.md

check-multiarch:
	@echo "Checking multi-arch support..."
	@docker buildx inspect --bootstrap || (echo "Buildx not ready; run 'docker buildx create --use'" && exit 1)
	@PLATFORMS=$$(docker buildx inspect | grep "Platforms:" | sed 's/.*Platforms: //; s/*//g; s/ *, */ /g; s/[[:space:]]\+/ /g' | sed 's/^ *\| *$$//g') && \
	  echo "Platforms supported: $$PLATFORMS" &&\
		if ! echo "$$PLATFORMS" | grep -q "linux/amd64"; then echo "\e[33mWarning: amd64 not supported"; fi && \
		if ! echo "$$PLATFORMS" | grep -q "linux/arm64"; then echo "\e[33mWarning: arm64 not supported"; fi

# 步骤 1: 构建应用镜像（使用 GoReleaser）
build-app-image: check-multiarch
	@echo "Building multi-arch app image with GoReleaser..."
	goreleaser release --snapshot --clean  # 测试；生产: goreleaser release
	@echo "App image built: $(APP_IMAGE) (amd64 + arm64)"

# 步骤 2: 下载/导出 MariaDB 和 Redis 镜像为 tar
export-images: build-app-image
	@echo "Pulling multi-arch images..."
	docker pull --platform linux/amd64 $(APP_IMAGE)
	docker pull --platform linux/arm64 $(APP_IMAGE)
	docker pull --platform linux/amd64 $(MARIADB_IMAGE)
	docker pull --platform linux/arm64 $(MARIADB_IMAGE)
	docker pull --platform linux/amd64 $(REDIS_IMAGE)
	docker pull --platform linux/arm64 $(REDIS_IMAGE)
	docker manifest create $(APP_IMAGE)-multi $(APP_IMAGE)-amd64 $(APP_IMAGE)-arm64  # 手动 manifest（可选，GoReleaser 已处理）
	docker save -o app-image.tar $(APP_IMAGE)  # 保存包含 amd64/arm64 的 manifest
	docker save -o mariadb.tar $(MARIADB_IMAGE)
	docker save -o redis.tar $(REDIS_IMAGE)
	@echo "Multi-arch images exported."

# 步骤 3: 打包 ZIP（镜像 tar + install.sh + docker-compose.yaml）
package-zip: export-images
	@echo "Packaging ZIP..."
	mkdir -p offline-package
	cp app-image.tar mariadb.tar redis.tar offline-package/
	cp $(INSTALL_SCRIPT) $(COMPOSE_FILE) offline-package/
	cd offline-package && zip -r ../$(ZIP_NAME) *
	rm -rf offline-package
	@echo "ZIP created: $(ZIP_NAME)"

# 完整一键构建 + 打包
build-and-package: package-zip

# 清理
clean:
	rm -f *.tar $(ZIP_NAME)
	docker image prune -f  # 清理无用镜像

# 帮助
help:
	@echo "Available targets:"
	@echo "  build-app-image  - Build app Docker image with GoReleaser"
	@echo "  export-images    - Export MariaDB/Redis + app images as tar"
	@echo "  package-zip      - Full package: build + export + ZIP"
	@echo "  clean            - Clean artifacts"
