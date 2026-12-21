 ELSE IF @Verb IN ('Attach','ReviseFile','Withdraw','Fetch')
 BEGIN
  StoreFile:
  DECLARE @fileName nvarchar(140),@number int,@blob varbinary(max),@upload xml,@content nvarchar(max);
  IF @Verb NOT IN ('Save','SendCase','Attach')
  BEGIN
   SELECT @fileName=FileName,@number=VersionNo FROM __APP__.Document WHERE DocumentId=@child AND RecordId=@id AND Withdrawn=0;
   IF @fileName IS NULL THROW 51025,'Select an available document on this record.',1;
  END
  IF @Verb='Fetch'
  BEGIN
   IF @FileVersionIn IS NOT NULL AND NULLIF(TRIM(@FileVersionIn),'') IS NOT NULL AND ISNULL(@fileVersion,0)<1 THROW 51026,'Specify a positive file version.',1;
   IF ISNULL(@fileVersion,0)=0 SET @fileVersion=@number;
   SELECT @data=FileValue FROM __APP__.DocumentVersion WHERE DocumentId=@child AND VersionNo=@fileVersion;
   IF @data IS NULL THROW 51027,'That file version is unavailable.',1;
   SET @message=CONCAT(@fileName,' · version ',@fileVersion,N' is ready.');
   GOTO OutputRecord;
  END
  IF @draft=0 AND NOT (@canPlan=1 AND @status='In progress') THROW 51028,'Files cannot be changed here.',1;
  IF @Verb='Withdraw'
  BEGIN
   UPDATE __APP__.Document SET Withdrawn=1 WHERE DocumentId=@child AND RecordId=@id;
   SET @message=N'Document withdrawn. History retained.';
  END
  ELSE
  BEGIN
   IF @FileIn IS NULL OR DATALENGTH(@FileIn)>3000000 THROW 51029,'Select a file up to 1 MiB.',1;
   SET @upload=TRY_CONVERT(xml,@FileIn);
   IF @upload IS NULL OR @upload.value('count(/*)','int')<>1 OR @upload.value('count(/file/*)','int')<>2 OR
    @upload.exist('/file/name/text()')<>1 OR @upload.exist('/file/content/text()')<>1 OR @upload.exist('/file/*/*')=1 OR
    @upload.value('string-length((/file/name)[1])','int')>120 THROW 51030,'Invalid K2 file.',1;
   DECLARE @name nvarchar(120)=@upload.value('(/file/name/text())[1]','nvarchar(120)');
   IF @name COLLATE Latin1_General_100_BIN2 LIKE N'%[^A-Za-z0-9._ -]%' OR @name LIKE '%..%' OR LEFT(@name,1) IN (' ','.')
     OR RIGHT(LOWER(@name),4) NOT IN ('.txt','.pdf','.png') THROW 51031,'Use a safe TXT, PDF or PNG file name.',1;
   SET @content=@upload.value('(/file/content/text())[1]','nvarchar(max)');
   IF @content COLLATE Latin1_General_100_BIN2 LIKE '%[^A-Za-z0-9+/=]%' OR LEN(@content)%4<>0 THROW 51032,'Invalid file encoding.',1;
   SET @blob=@upload.value('xs:base64Binary((/file/content/text())[1])','varbinary(max)');
   IF ISNULL(DATALENGTH(@blob),0) NOT BETWEEN 1 AND 1048576 OR
      (RIGHT(LOWER(@name),4)='.pdf' AND SUBSTRING(@blob,1,5)<>0x255044462D) OR
      (RIGHT(LOWER(@name),4)='.png' AND SUBSTRING(@blob,1,8)<>0x89504E470D0A1A0A) OR
      (RIGHT(LOWER(@name),4)='.txt' AND CHARINDEX(0x00,@blob)>0)
    THROW 51033,'File does not match the type or size policy.',1;
   IF @Verb IN ('Save','SendCase','Attach')
   BEGIN
    IF @TypeIn IS NULL OR LEN(@TypeIn)>80 THROW 51034,'Describe the document.',1;
    IF EXISTS(SELECT 1 FROM __APP__.Document WHERE FileName=@name AND RecordId=@id) THROW 51035,'Choose a version or a different file name.',1;
    SET @number=1;
    INSERT __APP__.Document(RecordId,FileName,Label,VersionNo) VALUES(@id,@name,@TypeIn,@number);
    SET @child=SCOPE_IDENTITY();
   END
   ELSE
   BEGIN
    IF @name<>@fileName THROW 51036,'Upload a new version with the original name.',1;
    SET @number+=1;
    UPDATE __APP__.Document SET VersionNo=@number WHERE DocumentId=@child AND RecordId=@id;
   END
   -- Rebuild the two-field envelope. Never trust submitted metadata or return arbitrary XML.
   INSERT __APP__.DocumentVersion(DocumentId,VersionNo,FileValue,ByteCount,CreatedBy,UploadedAt)
    VALUES(@child,@number,CONCAT(N'<file><name>',@name,N'</name><content>',@content,N'</content></file>'),DATALENGTH(@blob),@Caller,@now);
   IF @Verb IN ('Save','SendCase')
   BEGIN
    IF @SecondFileIn IS NOT NULL BEGIN SET @FileIn=@SecondFileIn;SET @SecondFileIn=NULL;GOTO StoreFile;END
    IF @ThirdFileIn IS NOT NULL BEGIN SET @FileIn=@ThirdFileIn;SET @ThirdFileIn=NULL;GOTO StoreFile;END
   END
   IF @Verb='SendCase' GOTO SubmitRecord;
   SET @message=CONCAT(N'File saved · ',@name,N' · version ',@number,N'.');
  END
 END
