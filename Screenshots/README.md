# Screenshots

Свежие игровые кадры сохраняются сюда скриптом `tests/take_screenshots.gd`.

## После локального прогона

Запустите Godot из корня проекта:

```sh
godot --headless --path . --import
xvfb-run -a godot --path . --rendering-driver opengl3 --script tests/take_screenshots.gd -- res://scenes/main/game.tscn shot all
```

Для конкретного вида замените `all` названием из массива `views` в `tests/take_screenshots.gd`, например `district_shop`, `district_apartment_blocks` или `garage_car_interior`. Изображения `shot_<вид>.jpg` будут созданы в этой папке и перезаписаны при следующем захвате.

GitHub Actions также снимает каждый вид отдельно и публикует полноразмерный JPEG как artifact `screenshot-<вид>` в успешном workflow. Кадры не коммитятся: JPEG-файлы игнорируются Git, чтобы не раздувать репозиторий.
