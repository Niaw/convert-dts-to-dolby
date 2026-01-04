@echo off
chcp 65001 >nul

set "INPUT_DIR=input"
set "OUTPUT_DIR=output"
set "TOOLS_DIR=tools"
set "TEMP_DIR=temp"
set "LOG_FILE=logs\log_audio_conversion.txt"

if not exist "%TEMP_DIR%" mkdir "%TEMP_DIR%"
if not exist "%OUTPUT_DIR%" mkdir "%OUTPUT_DIR%"
if not exist "logs" mkdir "logs"

echo. >> "%LOG_FILE%"
echo ================================================== >> "%LOG_FILE%"
echo Session : %date% %time% >> "%LOG_FILE%"
echo ================================================== >> "%LOG_FILE%"

for %%F in ("%INPUT_DIR%\*.mkv") do call :process_file "%%F"

echo.
echo ================================================== >> "%LOG_FILE%"
echo Fin session : %date% %time% >> "%LOG_FILE%"
echo ================================================== >> "%LOG_FILE%"
echo.
echo Traitement termine - Verifier dossier output
pause
exit /b

:process_file
setlocal enabledelayedexpansion
set "INPUT_FILE=%~1"
set "BASENAME=%~n1"
set "FILENAME=%~nx1"

echo.
echo ==================================================
echo Fichier : %FILENAME%
echo ==================================================
echo Fichier : %FILENAME% >> "%LOG_FILE%"

:: Analyse des pistes avec MediaInfo
echo Analyse des pistes audio...
%TOOLS_DIR%\MediaInfo.exe --Output=Text "%INPUT_FILE%" > "%TEMP_DIR%\mediainfo_full.txt"

:: Detection pistes DTS
set "HAS_DTS=0"

findstr /C:"DTS" "%TEMP_DIR%\mediainfo_full.txt" >nul
if not errorlevel 1 set "HAS_DTS=1"

if !HAS_DTS!==0 (
    echo Aucune piste DTS detectee, fichier ignore
    echo Ignore : pas de DTS >> "%LOG_FILE%"
    goto :cleanup
)

echo.
echo Pistes DTS detectees
echo Pistes DTS : Oui >> "%LOG_FILE%"

:: Liste des pistes avec mkvmerge
%TOOLS_DIR%\mkvmerge.exe -J "%INPUT_FILE%" > "%TEMP_DIR%\tracks.json"

:: Extraction pistes DTS uniquement
echo.
echo Analyse detaillee des pistes...
set "DTS_INDEX=0"

for /f "tokens=1,2,3 delims=:" %%a in ('%TOOLS_DIR%\mkvmerge.exe -i "%INPUT_FILE%" ^| findstr /C:"audio"') do (
    set "TRACK_LINE=%%a"
    set "CODEC_INFO=%%b %%c"
    set "TRACK_ID=!TRACK_LINE:Track ID =!"
    set "TRACK_ID=!TRACK_ID: =!"
    
    :: Verification si c'est du DTS
    echo !CODEC_INFO! | findstr /C:"DTS" >nul
    if not errorlevel 1 (
        echo   Extraction piste DTS !DTS_INDEX! ^(Track !TRACK_ID!^)
        echo   Extraction piste DTS !DTS_INDEX! ^(Track !TRACK_ID!^) >> "%LOG_FILE%"
        echo   Commande: %TOOLS_DIR%\mkvextract.exe tracks "%INPUT_FILE%" !TRACK_ID!:"%TEMP_DIR%\dts_!DTS_INDEX!.mka"
        echo   Commande: %TOOLS_DIR%\mkvextract.exe tracks "%INPUT_FILE%" !TRACK_ID!:"%TEMP_DIR%\dts_!DTS_INDEX!.mka" >> "%LOG_FILE%"
        %TOOLS_DIR%\mkvextract.exe tracks "%INPUT_FILE%" !TRACK_ID!:"%TEMP_DIR%\dts_!DTS_INDEX!.mka"
        echo. >> "%LOG_FILE%"
        
        :: Detection nombre de canaux
        echo   Commande: %TOOLS_DIR%\MediaInfo.exe --Inform="Audio;%%%%Channel(s)%%%%" "%TEMP_DIR%\dts_!DTS_INDEX!.mka"
        %TOOLS_DIR%\MediaInfo.exe --Inform="Audio;%%Channel(s)%%" "%TEMP_DIR%\dts_!DTS_INDEX!.mka" > "%TEMP_DIR%\channels_!DTS_INDEX!.txt"
        
        set "CHANNEL_VALUE="
        for /f "tokens=1 delims= " %%c in (%TEMP_DIR%\channels_!DTS_INDEX!.txt) do (
            if not defined CHANNEL_VALUE set "CHANNEL_VALUE=%%c"
        )
        set "DTS_CHANNELS_!DTS_INDEX!=!CHANNEL_VALUE!"
        set "DTS_TRACK_!DTS_INDEX!=!TRACK_ID!"
        del "%TEMP_DIR%\channels_!DTS_INDEX!.txt"
        
        echo     Canaux : !CHANNEL_VALUE!
        echo     Canaux : !CHANNEL_VALUE! >> "%LOG_FILE%"
        
        echo !CODEC_INFO! | findstr /C:"DTS-HD Master Audio" >nul
        if not errorlevel 1 (
            echo     Type : DTS-HD MA -^> TrueHD lossless
            echo     Type : DTS-HD MA -^> TrueHD lossless >> "%LOG_FILE%"
            set "DTS_TYPE_!DTS_INDEX!=TRUEHD"
        ) else (
            echo     Type : DTS -^> EAC3
            echo     Type : DTS -^> EAC3 >> "%LOG_FILE%"
            set "DTS_TYPE_!DTS_INDEX!=EAC3"
        )
        
        set /a DTS_INDEX+=1
    ) else (
        echo   Piste audio Track !TRACK_ID! - !CODEC_INFO! - conservee
        echo   Piste audio Track !TRACK_ID! - !CODEC_INFO! - conservee >> "%LOG_FILE%"
    )
)

set "TOTAL_DTS=!DTS_INDEX!"
echo Total pistes DTS : !TOTAL_DTS!

:: Conversion des pistes DTS
echo.
echo Conversion des pistes DTS...
echo Heure debut : %TIME% >> "%LOG_FILE%"

set "CONVERTED_COUNT=0"
set "CONVERSION_ERROR=0"

for /L %%i in (0,1,!TOTAL_DTS!) do (
    if defined DTS_TYPE_%%i (
        set "INPUT_AUDIO=%TEMP_DIR%\dts_%%i.mka"
        set "OUTPUT_AUDIO=%TEMP_DIR%\dts_%%i_converted.mka"
        set "CHANNELS=!DTS_CHANNELS_%%i!"
        
        if "!DTS_TYPE_%%i!"=="TRUEHD" (
            echo   Conversion piste DTS %%i vers TrueHD lossless...
            echo   Conversion piste DTS %%i vers TrueHD lossless >> "%LOG_FILE%"
            echo   Commande: %TOOLS_DIR%\ffmpeg.exe -hide_banner -i "!INPUT_AUDIO!" -c:a truehd -strict -2 -f truehd "!OUTPUT_AUDIO!"
            echo   Commande: %TOOLS_DIR%\ffmpeg.exe -hide_banner -i "!INPUT_AUDIO!" -c:a truehd -strict -2 -f truehd "!OUTPUT_AUDIO!" >> "%LOG_FILE%"
            %TOOLS_DIR%\ffmpeg.exe -hide_banner -i "!INPUT_AUDIO!" -c:a truehd -strict -2 -f truehd "!OUTPUT_AUDIO!" >> "%LOG_FILE%" 2>&1
            echo   Conversion terminee
        )
        
        if "!DTS_TYPE_%%i!"=="EAC3" (
            :: Adaptation bitrate selon canaux
            if !CHANNELS! LEQ 2 (
                set "BITRATE=256k"
                echo   Conversion piste DTS %%i vers EAC3 stereo ^(256 kbps^)...
                echo   Conversion piste DTS %%i vers EAC3 stereo ^(256 kbps^) >> "%LOG_FILE%"
            ) else if !CHANNELS! LEQ 4 (
                set "BITRATE=448k"
                echo   Conversion piste DTS %%i vers EAC3 4.0 ^(448 kbps^)...
                echo   Conversion piste DTS %%i vers EAC3 4.0 ^(448 kbps^) >> "%LOG_FILE%"
            ) else if !CHANNELS! LEQ 6 (
                set "BITRATE=640k"
                echo   Conversion piste DTS %%i vers EAC3 5.1 ^(640 kbps^)...
                echo   Conversion piste DTS %%i vers EAC3 5.1 ^(640 kbps^) >> "%LOG_FILE%"
            ) else (
                set "BITRATE=768k"
                echo   Conversion piste DTS %%i vers EAC3 7.1+ ^(768 kbps^)...
                echo   Conversion piste DTS %%i vers EAC3 7.1+ ^(768 kbps^) >> "%LOG_FILE%"
            )
            echo   Commande: %TOOLS_DIR%\ffmpeg.exe -hide_banner -i "!INPUT_AUDIO!" -c:a eac3 -b:a !BITRATE! -f eac3 "!OUTPUT_AUDIO!"
            echo   Commande: %TOOLS_DIR%\ffmpeg.exe -hide_banner -i "!INPUT_AUDIO!" -c:a eac3 -b:a !BITRATE! -f eac3 "!OUTPUT_AUDIO!" >> "%LOG_FILE%"
            %TOOLS_DIR%\ffmpeg.exe -hide_banner -i "!INPUT_AUDIO!" -c:a eac3 -b:a !BITRATE! -f eac3 "!OUTPUT_AUDIO!" >> "%LOG_FILE%" 2>&1
            echo   Conversion terminee
        )
        
        if exist "!OUTPUT_AUDIO!" (
            del "!INPUT_AUDIO!"
            move /Y "!OUTPUT_AUDIO!" "!INPUT_AUDIO!" >nul
            set /a CONVERTED_COUNT+=1
        ) else (
            echo.
            echo     ERREUR : Conversion echouee pour piste DTS %%i
            echo     ERREUR : Conversion echouee pour piste DTS %%i >> "%LOG_FILE%"
            echo     Traitement du fichier interrompu
            echo     Traitement du fichier interrompu >> "%LOG_FILE%"
            set "CONVERSION_ERROR=1"
        )
    )
)

if !CONVERSION_ERROR!==1 (
    echo.
    echo ==================================================
    echo ERREUR : Conversion echouee
    echo Fichier non traite : %FILENAME%
    echo ==================================================
    echo ERREUR : Fichier non traite suite a echec conversion >> "%LOG_FILE%"
    goto :cleanup
)

echo Heure fin conversion : %TIME% >> "%LOG_FILE%"
echo Pistes converties : !CONVERTED_COUNT! >> "%LOG_FILE%"

:: Remux avec mkvmerge - Conservation ordre et metadonnees
echo.
echo Remux final...
set "OUTPUT_TEMP=%TEMP_DIR%\output_final.mkv"
set "OUTPUT_FINAL=%BASENAME%_no-dts.mkv"

:: Construction commande mkvmerge avec ordre preserve
set MKV_CMD=%TOOLS_DIR%\mkvmerge.exe -o "%OUTPUT_TEMP%" --no-audio "%INPUT_FILE%"

:: Parser les pistes audio dans l'ordre
for /f "tokens=1,2,3 delims=:" %%a in ('%TOOLS_DIR%\mkvmerge.exe -i "%INPUT_FILE%" ^| findstr /C:"audio"') do (
    set "TRACK_LINE=%%a"
    set "CODEC_INFO=%%b %%c"
    set "TRACK_ID=!TRACK_LINE:Track ID =!"
    set "TRACK_ID=!TRACK_ID: =!"
    
    :: Chercher si c'est du DTS
    set "IS_DTS=0"
    set "DTS_FILE_INDEX="
    echo !CODEC_INFO! | findstr /C:"DTS" >nul
    if not errorlevel 1 (
        set "IS_DTS=1"
        :: Trouver l'index du fichier DTS converti correspondant
        for /L %%d in (0,1,!TOTAL_DTS!) do (
            if defined DTS_TRACK_%%d (
                if "!DTS_TRACK_%%d!"=="!TRACK_ID!" (
                    set "DTS_FILE_INDEX=%%d"
                )
            )
        )
    )
    
    if !IS_DTS!==1 (
        :: Ajouter piste DTS convertie
        if defined DTS_FILE_INDEX (
            set MKV_CMD=!MKV_CMD! "%TEMP_DIR%\dts_!DTS_FILE_INDEX!.mka"
        )
    ) else (
        :: Extraire et ajouter piste non-DTS
        set "AUDIO_FILE=%TEMP_DIR%\audio_!TRACK_ID!.mka"
        %TOOLS_DIR%\mkvextract.exe tracks "%INPUT_FILE%" !TRACK_ID!:"!AUDIO_FILE!" >nul 2>&1
        set MKV_CMD=!MKV_CMD! "!AUDIO_FILE!"
    )
)

echo Execution mkvmerge...
echo Commande : !MKV_CMD! >> "%LOG_FILE%"
!MKV_CMD! >> "%LOG_FILE%" 2>&1

echo Heure fin remux : %TIME% >> "%LOG_FILE%"

if exist "%OUTPUT_TEMP%" (
    move /Y "%OUTPUT_TEMP%" "%OUTPUT_DIR%\!OUTPUT_FINAL!" >nul
    echo.
    echo ================================================== 
    echo Conversion reussie
    echo Fichier de sortie : !OUTPUT_FINAL!
    echo ================================================== 
    echo Conversion OK >> "%LOG_FILE%"
    echo Fichier de sortie : !OUTPUT_FINAL! >> "%LOG_FILE%"
) else (
    echo ERREUR : Fichier de sortie non cree
    echo ERREUR : Fichier de sortie non cree >> "%LOG_FILE%"
)

:cleanup
del "%TEMP_DIR%\mediainfo_full.txt" "%TEMP_DIR%\tracks.json" >nul 2>&1
del "%TEMP_DIR%\dts_*.mka" "%TEMP_DIR%\audio_*.mka" >nul 2>&1
del "%TEMP_DIR%\output_final.mkv" >nul 2>&1
del log*.txt >nul 2>&1
endlocal
exit /b
