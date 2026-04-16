
# User-defined variables
WORK_DIR="./project"
ARCHIVE_ROOT="./backup"
CURRENT_DATE=$(date +%Y-%m-%d)
ARCHIVE_FOLDER="$ARCHIVE_ROOT/archive_$CURRENT_DATE"
SUMMARY_FILE="summary_$(date +%Y%m%d).txt"
ERROR_LOG="errors_$(date +%Y%m%d).log"

# Create archive destination
mkdir -p "$ARCHIVE_FOLDER"

# Initialize logging
echo "========== Cleanup Process Initiated: $(date) ==========" >> "$ERROR_LOG"
echo "File Cleanup Summary - Generated on $CURRENT_DATE" > "$SUMMARY_FILE"
echo "----------------------------------------" >> "$SUMMARY_FILE"

echo "Scanning for and deleting outdated .tmp files..."
find "$WORK_DIR" -type f -iname "*.tmp" -mtime +7 -fprintf "$SUMMARY_FILE" "DELETED: %p\n" 2>> "$ERROR_LOG" \
     -exec rm -f {} \;


# Check if backup location has sufficient capacity (fail at 85% usage)
DISK_UTILIZATION=$(df -h "$ARCHIVE_ROOT" | tail -1 | awk '{print $5}' | tr -d '%')

if [ "$DISK_UTILIZATION" -ge 85 ]; then
    echo "CRITICAL: Storage utilization at ${DISK_UTILIZATION}% - exceeding safety threshold" | tee -a "$ERROR_LOG"
    echo "Operation aborted to prevent disk overflow" | tee -a "$ERROR_LOG"
    exit 1
fi


echo "Archiving files older than 30 days (preserving directory hierarchy)..."

# Generate list of eligible files
find "$WORK_DIR" -type f -mtime +30 ! -name "*.tmp" -print0 > temp_file_list.txt

# Process each file for archival
while IFS= read -r -d '' source_file; do
    
    # Check write permissions before attempting move
    if [ ! -w "$source_file" ]; then
        echo "WARNING: Insufficient permissions for: $source_file" >> "$ERROR_LOG"
        continue
    fi
    
    # Build destination path
    relative_path="${source_file#$WORK_DIR/}"
    target_location="$ARCHIVE_FOLDER/$relative_path"
    
    # Handle naming collisions (append timestamp if duplicate exists)
    if [ -e "$target_location" ]; then
        base_name="${target_location%.*}"
        extension="${target_location##*.}"
        timestamp_suffix=$(date +%s)
        target_location="${base_name}_${timestamp_suffix}.${extension}"
    fi
    
    # Create parent directories and move file
    mkdir -p "$(dirname "$target_location")"
    
    if mv "$source_file" "$target_location" 2>/dev/null; then
        echo "ARCHIVED: $source_file -> $target_location" >> "$SUMMARY_FILE"
    else
        echo "FAILED: Could not archive $source_file" >> "$ERROR_LOG"
    fi
    
done < temp_file_list.txt


ARCHIVED_SIZE=$(du -sh "$ARCHIVE_FOLDER" 2>/dev/null | cut -f1)

if [ -z "$ARCHIVED_SIZE" ]; then
    ARCHIVED_SIZE="0 bytes"
fi

echo "----------------------------------------" >> "$SUMMARY_FILE"
echo "Total Storage Archived: $ARCHIVED_SIZE" >> "$SUMMARY_FILE"
echo "Archive Location: $ARCHIVE_FOLDER" >> "$SUMMARY_FILE"

# Cleanup temporary files
rm -f temp_file_list.txt

# Final status message
echo "==========================================="
echo "Cleanup operation completed successfully!"
echo "Detailed summary: $SUMMARY_FILE"
echo "Error log (if any): $ERROR_LOG"
echo "==========================================="